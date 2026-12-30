#!/usr/bin/env python3
"""Google Play API tool for com.azyaona.app only.

Modes:
  inventory  read-only edit, then delete it (nothing sent)
  publish    data safety + bundle + listings + images + production + explicit send
  verify     independent read-back in a fresh edit, then delete it
Secrets come from CI env only and are never printed.
"""
import csv
import glob
import json
import os
import sys

PKG = "com.azyaona.app"
PB = "https://androidpublisher.googleapis.com/androidpublisher/v3/applications"
UP = "https://androidpublisher.googleapis.com/upload/androidpublisher/v3/applications"
VERSION_CODE = 10001
VERSION_NAME = "1.0.0"
LOCALES = ["en-US", "ar"]


def session():
    from google.auth.transport.requests import AuthorizedSession
    from google.oauth2 import service_account

    info = json.loads(os.environ["PLAY_SA_JSON"])
    creds = service_account.Credentials.from_service_account_info(
        info, scopes=["https://www.googleapis.com/auth/androidpublisher"]
    )
    return AuthorizedSession(creds)


def req(s, method, url, body=None, data=None, ctype=None):
    headers = {"Content-Type": ctype} if ctype else None
    r = s.request(method, url, json=body, data=data, headers=headers, timeout=180)
    try:
        d = r.json() if r.text else {}
    except Exception:
        d = {"raw": r.text[:1000]}
    if r.status_code == 429:
        print("HARD STOP 429 Play rate limit", flush=True)
        os._exit(2)
    return r.status_code, d


def must(label, status, data, ok=(200, 201, 204)):
    print(label, status, json.dumps(data, ensure_ascii=False)[:900], flush=True)
    if status not in ok:
        raise SystemExit(f"FAILED {label} status={status}")
    return data


def read_state(s, label):
    st, ed = req(s, "POST", f"{PB}/{PKG}/edits", {})
    must(label + " EDIT_CREATE", st, {"id": ed.get("id")})
    eid = ed["id"]
    summary = {}
    try:
        st, det = req(s, "GET", f"{PB}/{PKG}/edits/{eid}/details")
        print(label, "DETAILS", st, json.dumps(det, ensure_ascii=False)[:900])
        summary["details"] = det
        st, lst = req(s, "GET", f"{PB}/{PKG}/edits/{eid}/listings")
        summary["listings"] = []
        for item in lst.get("listings", []):
            lang = item.get("language")
            print(
                label,
                "LISTING",
                lang,
                "title=",
                item.get("title"),
                "short_len=",
                len(item.get("shortDescription") or ""),
                "full_len=",
                len(item.get("fullDescription") or ""),
            )
            images = {}
            for itype in (
                "icon",
                "featureGraphic",
                "phoneScreenshots",
                "sevenInchScreenshots",
                "tenInchScreenshots",
            ):
                st2, imgs = req(
                    s, "GET", f"{PB}/{PKG}/edits/{eid}/listings/{lang}/{itype}"
                )
                count = len(imgs.get("images", [])) if isinstance(imgs, dict) else -1
                images[itype] = count
                print(label, "IMAGES", lang, itype, st2, count)
            summary["listings"].append(
                {
                    "language": lang,
                    "title": item.get("title"),
                    "shortDescription": item.get("shortDescription"),
                    "fullDescription": item.get("fullDescription"),
                    "images": images,
                }
            )
        st, tr = req(s, "GET", f"{PB}/{PKG}/edits/{eid}/tracks")
        print(label, "TRACKS", st, json.dumps(tr, ensure_ascii=False)[:2500])
        summary["tracks"] = tr
        st, bun = req(s, "GET", f"{PB}/{PKG}/edits/{eid}/bundles")
        codes = [b.get("versionCode") for b in bun.get("bundles", [])]
        print(
            label,
            "BUNDLES",
            st,
            "count=",
            len(codes),
            "max=",
            max(codes) if codes else None,
            "has10001=",
            VERSION_CODE in codes,
        )
        summary["bundleCodes"] = codes
        return summary
    finally:
        st, _ = req(s, "DELETE", f"{PB}/{PKG}/edits/{eid}")
        print(label, "EDIT_DELETED", st)


def validate_data_safety(path):
    rows = list(csv.reader(open(path, encoding="utf-8")))
    assert rows[0][0].startswith("Question ID"), "bad header"
    answers = {(r[0], r[1]): r[2] for r in rows[1:] if len(r) > 2}
    assert answers.get(("PSL_DATA_COLLECTION_COLLECTS_PERSONAL_DATA", "")) == "false"
    # Play rejected answering account-creation / deletion questions for
    # this app when no data is collected (400, run 52760697749), so the
    # only answers are collects=false and outside-accounts=false.
    true_rows = [k for k, v in answers.items() if v == "true"]
    assert true_rows == [], true_rows
    print(
        "DS_STRUCTURAL_OK rows=",
        len(rows) - 1,
        "true_rows=",
        true_rows,
        "blank_ephemeral_selected=0",
    )
    return open(path, encoding="utf-8").read()


def load_listing(locale):
    with open(f"store/listings/{locale}.json", encoding="utf-8") as f:
        return json.load(f)


def production_already_has_version(tracks):
    for track in tracks.get("tracks", []):
        if track.get("track") != "production":
            continue
        for release in track.get("releases", []):
            codes = [str(c) for c in release.get("versionCodes", [])]
            if str(VERSION_CODE) in codes:
                return release
    return None


def publish(s):
    # Guard: never re-send the same version twice.
    before = read_state(s, "BEFORE")
    existing = production_already_has_version(before.get("tracks") or {})
    if existing:
        print("ALREADY_IN_PRODUCTION", json.dumps(existing, ensure_ascii=False))
        raise SystemExit("Version 10001 is already in production; not re-sending.")

    # 1) Data Safety (write-only API; 204 is the evidence).
    csv_text = validate_data_safety("store/data-safety.csv")
    st, d = req(s, "POST", f"{PB}/{PKG}/dataSafety", {"safetyLabels": csv_text})
    must("DATA_SAFETY_POST", st, d, ok=(204, 200))

    # 2) Edit: bundle, details, listings, images, production track.
    st, ed = req(s, "POST", f"{PB}/{PKG}/edits", {})
    must("EDIT_CREATE", st, {"id": ed.get("id")})
    eid = ed["id"]
    try:
        return publish_edit(s, eid)
    except BaseException:
        # Never leave a failed edit hanging. Deleting an already
        # committed edit is harmless and is reported in the log.
        st2, d2 = req(s, "DELETE", f"{PB}/{PKG}/edits/{eid}")
        print("FAILED_EDIT_CLEANUP", st2, json.dumps(d2)[:300], flush=True)
        raise


def publish_edit(s, eid):
    st, bun = req(s, "GET", f"{PB}/{PKG}/edits/{eid}/bundles")
    existing_codes = [b.get("versionCode") for b in bun.get("bundles", [])]
    print("BUNDLES_IN_EDIT", st, existing_codes)
    if VERSION_CODE in existing_codes:
        print("BUNDLE_REUSE versionCode already uploaded", VERSION_CODE)
    else:
        aabs = glob.glob("build/app/outputs/bundle/release/*.aab")
        assert aabs, "no AAB found"
        with open(aabs[0], "rb") as f:
            data = f.read()
        print("AAB", aabs[0], len(data), "bytes")
        st, d = req(
            s,
            "POST",
            f"{UP}/{PKG}/edits/{eid}/bundles?uploadType=media",
            data=data,
            ctype="application/octet-stream",
        )
        must("BUNDLE_UPLOAD", st, d)
        assert d.get("versionCode") == VERSION_CODE, d

    st, det = req(s, "GET", f"{PB}/{PKG}/edits/{eid}/details")
    print("DETAILS_BEFORE", st, json.dumps(det, ensure_ascii=False)[:600])
    new_det = {
        "contactEmail": "info@roidnet.com",
        "contactPhone": "+905510185488",
        "contactWebsite": "https://roidnet.com",
        "defaultLanguage": "ar",
    }
    st, d = req(s, "PUT", f"{PB}/{PKG}/edits/{eid}/details", new_det)
    must("DETAILS_PUT", st, d)

    # Remove stale listings in locales we do not ship, so no old text or
    # images from the removed app stay on the store page.
    st, lst = req(s, "GET", f"{PB}/{PKG}/edits/{eid}/listings")
    for item in lst.get("listings", []):
        lang = item.get("language")
        if lang not in LOCALES:
            st2, d2 = req(s, "DELETE", f"{PB}/{PKG}/edits/{eid}/listings/{lang}")
            print("STALE_LISTING_DELETE", lang, st2, json.dumps(d2)[:300])

    release_notes = []
    for locale in LOCALES:
        listing = load_listing(locale)
        release_notes.append(
            {"language": locale, "text": listing["releaseNotes"]}
        )
        body = {
            "language": locale,
            "title": listing["title"],
            "shortDescription": listing["shortDescription"],
            "fullDescription": listing["fullDescription"],
            "video": "",
        }
        st, d = req(s, "PUT", f"{PB}/{PKG}/edits/{eid}/listings/{locale}", body)
        must(
            f"LISTING_PUT {locale}",
            st,
            {"language": d.get("language"), "title": d.get("title")},
        )

        shots = sorted(glob.glob(f"store/screenshots/{locale}/*.png"))
        assert len(shots) == 8, (locale, shots)
        feature = "store/feature-en.png" if locale == "en-US" else "store/feature-ar.png"
        images = [("icon", "store/icon-512.png"), ("featureGraphic", feature)]
        images += [("phoneScreenshots", p) for p in shots]
        for itype in (
            "icon",
            "featureGraphic",
            "phoneScreenshots",
            "sevenInchScreenshots",
            "tenInchScreenshots",
        ):
            st2, _ = req(
                s, "DELETE", f"{PB}/{PKG}/edits/{eid}/listings/{locale}/{itype}"
            )
            print("IMAGES_DELETE", locale, itype, st2)
        for itype, path in images:
            with open(path, "rb") as f:
                img = f.read()
            st, d = req(
                s,
                "POST",
                f"{UP}/{PKG}/edits/{eid}/listings/{locale}/{itype}?uploadType=media",
                data=img,
                ctype="image/png",
            )
            must(
                f"IMAGE_UPLOAD {locale} {itype} {os.path.basename(path)}",
                st,
                {"id": (d.get("image") or {}).get("id")},
            )

    track = {
        "track": "production",
        "releases": [
            {
                "name": VERSION_NAME,
                "versionCodes": [str(VERSION_CODE)],
                "status": "completed",
                "releaseNotes": release_notes,
            }
        ],
    }
    st, d = req(s, "PUT", f"{PB}/{PKG}/edits/{eid}/tracks/production", track)
    must("TRACK_PUT production", st, d)

    st, d = req(s, "POST", f"{PB}/{PKG}/edits/{eid}:validate", {})
    print("EDIT_VALIDATE", st, json.dumps(d, ensure_ascii=False)[:1800])
    validate_message = json.dumps(d, ensure_ascii=False)
    if st >= 400 and "changesNotSentForReview" not in validate_message:
        raise SystemExit(
            f"VALIDATE_FAILED status={st} body={validate_message[:1500]}"
        )

    # 3) Explicit send for review where Google accepts it.
    st, d = req(
        s,
        "POST",
        f"{PB}/{PKG}/edits/{eid}:commit?changesNotSentForReview=false",
        {},
    )
    print("EDIT_COMMIT_SEND", st, json.dumps(d, ensure_ascii=False)[:1800])
    if st < 400:
        print(
            "SENT_FOR_REVIEW explicit changesNotSentForReview=false commit_status=",
            st,
        )
        return
    message = json.dumps(d, ensure_ascii=False)
    if "changesNotSentForReview" not in message:
        raise SystemExit(f"COMMIT_FAILED status={st} body={message[:1500]}")

    # This removed app cannot auto-send listing/image changes. Save the
    # complete edit as pending changes first. A declaration blocker is
    # reported exactly and the caller deletes the uncommitted edit.
    st, d = req(
        s,
        "POST",
        f"{PB}/{PKG}/edits/{eid}:commit?changesNotSentForReview=true",
        {},
    )
    print("EDIT_COMMIT_DRAFT", st, json.dumps(d, ensure_ascii=False)[:1800])
    if st >= 400:
        raise SystemExit(
            f"DRAFT_COMMIT_FAILED status={st} body={json.dumps(d, ensure_ascii=False)[:1500]}"
        )
    print("DRAFT_SAVED pending changes committed with changesNotSentForReview=true")

    # Try once to send the pending changes from a fresh edit. If Google
    # still reserves that press for Play Console, keep the saved draft
    # and fail clearly instead of claiming it was sent.
    st, ed2 = req(s, "POST", f"{PB}/{PKG}/edits", {})
    must("SEND_EDIT_CREATE", st, {"id": ed2.get("id")})
    eid2 = ed2["id"]
    try:
        st, d = req(s, "POST", f"{PB}/{PKG}/edits/{eid2}:validate", {})
        print("SEND_EDIT_VALIDATE", st, json.dumps(d, ensure_ascii=False)[:1800])
        st, d = req(
            s,
            "POST",
            f"{PB}/{PKG}/edits/{eid2}:commit?changesNotSentForReview=false",
            {},
        )
        print("SEND_COMMIT", st, json.dumps(d, ensure_ascii=False)[:1800])
        if st < 400:
            print(
                "SENT_FOR_REVIEW explicit changesNotSentForReview=false commit_status=",
                st,
            )
            return
        raise SystemExit(
            "DRAFT_SAVED_NOT_SENT console_send_required status="
            f"{st} body={json.dumps(d, ensure_ascii=False)[:1500]}"
        )
    except BaseException:
        st2, d2 = req(s, "DELETE", f"{PB}/{PKG}/edits/{eid2}")
        print("SEND_EDIT_CLEANUP", st2, json.dumps(d2)[:300], flush=True)
        raise


def main():
    mode = sys.argv[1] if len(sys.argv) > 1 else "inventory"
    print("PACKAGE", PKG, "MODE", mode, flush=True)
    s = session()
    if mode == "inventory":
        read_state(s, "INVENTORY")
    elif mode == "verify":
        summary = read_state(s, "VERIFY")
        release = production_already_has_version(summary.get("tracks") or {})
        print("VERIFY_PRODUCTION_RELEASE", json.dumps(release, ensure_ascii=False))
        if not release:
            raise SystemExit("VERIFY_FAILED version 10001 not in production track")
        expected_details = {
            "contactEmail": "info@roidnet.com",
            "contactPhone": "+905510185488",
            "contactWebsite": "https://roidnet.com",
            "defaultLanguage": "ar",
        }
        for key, value in expected_details.items():
            assert summary.get("details", {}).get(key) == value, (
                key,
                summary.get("details"),
            )
        print("VERIFY_DETAILS_OK", json.dumps(expected_details, ensure_ascii=False))
        by_locale = {item["language"]: item for item in summary.get("listings", [])}
        assert set(by_locale) == set(LOCALES), by_locale.keys()
        expected_notes = {}
        for locale in LOCALES:
            expected = load_listing(locale)
            expected_notes[locale] = expected["releaseNotes"]
            item = by_locale[locale]
            assert item["title"] == expected["title"], item
            assert item["shortDescription"] == expected["shortDescription"], item
            assert item["fullDescription"] == expected["fullDescription"], item
            images = item["images"]
            assert images.get("icon") == 1, item
            assert images.get("featureGraphic") == 1, item
            assert images.get("phoneScreenshots") == 8, item
            assert images.get("sevenInchScreenshots") == 0, item
            assert images.get("tenInchScreenshots") == 0, item
            print(
                "VERIFY_LISTING_OK",
                locale,
                item["title"],
                "short_len=",
                len(item["shortDescription"]),
                "full_len=",
                len(item["fullDescription"]),
                "images=",
                images,
            )
        assert release.get("name") == VERSION_NAME, release
        assert release.get("status") == "completed", release
        notes = {
            item.get("language"): item.get("text")
            for item in release.get("releaseNotes", [])
        }
        assert notes == expected_notes, notes
        print("VERIFY_RELEASE_NOTES_OK", json.dumps(notes, ensure_ascii=False))
        assert VERSION_CODE in summary.get("bundleCodes", []), summary
        print("VERIFY_OK exact listings, details, images, notes and bundle")
    elif mode == "publish":
        publish(s)
    else:
        raise SystemExit("unknown mode " + mode)


if __name__ == "__main__":
    main()

