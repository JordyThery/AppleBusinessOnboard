#!/bin/zsh
# make-example-profile.sh — generate both settings profiles in Deploy/ from
# their .plist files:
#
#   be.jordythery.applebusinessonboard.plist          → .mobileconfig (starter)
#   be.jordythery.applebusinessonboard.example.plist  → .example.mobileconfig
#
# Apple Business accepts the settings only as a managed-preferences payload
# (com.apple.ManagedClient.preferences). macOS writes the settings inside it
# to /Library/Managed Preferences/be.jordythery.applebusinessonboard.plist.
# DeployExampleTests fails if a .mobileconfig and its .plist differ.

set -euo pipefail

REPO_ROOT="${0:A:h:h}"
DEPLOY="$REPO_ROOT/Deploy"

/usr/bin/env python3 - "$DEPLOY" <<'PYTHON'
import plistlib
import sys

deploy = sys.argv[1]
domain = "be.jordythery.applebusinessonboard"

# Fixed UUIDs: a new UUID makes MDM treat the profile as a different one.
profiles = [
    {
        "source": f"{deploy}/{domain}.plist",
        "destination": f"{deploy}/{domain}.mobileconfig",
        "payload_uuid": "3C324DFE-20AA-4AF6-91AA-9E98D0CA299A",
        "profile_uuid": "A38BE3D2-9720-49C4-92BB-80DA05DD4AAC",
        "identifier": f"{domain}.profile",
        "payload_name": "Apple Business Onboard settings",
        "profile_name": "Apple Business Onboard",
        "description": (
            "Settings for Apple Business Onboard. Generated from "
            f"{domain}.plist by Scripts/make-example-profile.sh."
        ),
    },
    {
        "source": f"{deploy}/{domain}.example.plist",
        "destination": f"{deploy}/{domain}.example.mobileconfig",
        "payload_uuid": "DD44931D-4001-4B55-B21A-5BADD6F9A2F2",
        "profile_uuid": "CC631071-DC4B-481E-878C-12125E86ACCB",
        "identifier": f"{domain}.example",
        "payload_name": "Apple Business Onboard settings (example)",
        "profile_name": "Apple Business Onboard (example — every key)",
        "description": (
            "Every available Apple Business Onboard setting. The annotated version, with a "
            f"comment on each key, is {domain}.example.plist."
        ),
    },
]

for spec in profiles:
    with open(spec["source"], "rb") as handle:
        settings = plistlib.load(handle)

    payload = {
        "PayloadType": "com.apple.ManagedClient.preferences",
        "PayloadIdentifier": f"{spec['identifier']}.settings",
        "PayloadUUID": spec["payload_uuid"],
        "PayloadDisplayName": spec["payload_name"],
        "PayloadVersion": 1,
        "PayloadContent": {
            domain: {
                "Forced": [
                    {"mcx_preference_settings": settings},
                ],
            },
        },
    }

    profile = {
        "PayloadContent": [payload],
        "PayloadType": "Configuration",
        "PayloadIdentifier": spec["identifier"],
        "PayloadUUID": spec["profile_uuid"],
        "PayloadDisplayName": spec["profile_name"],
        "PayloadOrganization": "Contoso",
        "PayloadDescription": spec["description"],
        "PayloadScope": "System",
        "PayloadVersion": 1,
        "PayloadRemovalDisallowed": False,
    }

    with open(spec["destination"], "wb") as handle:
        plistlib.dump(profile, handle, fmt=plistlib.FMT_XML, sort_keys=True)
    print(spec["destination"])
PYTHON

for profile in "$DEPLOY"/*.mobileconfig; do
    /usr/bin/plutil -lint "$profile"
done
echo "==> wrote both settings profiles"
