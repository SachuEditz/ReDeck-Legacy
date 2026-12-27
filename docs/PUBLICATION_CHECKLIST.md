# Source publication gate

The owner selected MIT and confirmed rights to original source and artwork, with the copyright name SachuEditz. No release or change to repository visibility has been performed.

## Private update and review

- Back up the existing working repository and the installed 4.3.1/4.3.2 builds separately; never commit builds.
- Review the source archive and merge its files into the existing private repository. Do not delete the existing .git folder or rewrite history automatically.
- Review git status and git diff (including newly staged files). Make sure user identity uses the desired public pseudonym and GitHub noreply email.
- Run the local tools/audit_repository.py from the repository root. It checks staged files and reachable committed history, prints paths and counts rather than credential or email values, and is a heuristic only. Before running it fetch the intended remote and tags; local refs do not reveal hidden server history or release attachments.
- Independently inspect all old branches, tags, release assets, repository issues, wikis, Actions artifacts and associated account profile for sensitive information. Remove or rotate any exposed credential before publication; making a repository private again does not revoke copied data. Do not send private key material or secret scanner output containing values to anyone.
- Independent security review remains required before publication: verify authorization and request validation on the supported entry point, pairing reset and storage, legacy SSH transport restrictions, resource bounds, and mutation safety. Known transport limitations are disclosed in SECURITY.md.
- Verify name/branding rights; review source and dependency notices; confirm no protected SDK or music is included.

## Source-only publication (after gate passes)

- Commit the reviewed changes in the existing private repository, and push to the intended remote. Tag the reviewed commit as v4.3.2-beta.1 (do not force-overwrite an existing tag).
- Inspect the resulting repository tree and source archive on GitHub. Do not publish the old private installers or IPA files, even if their tags appear on the Releases page.
- Only after the owner explicitly approves visibility change and checks pass, switch the existing repository to public. Create source-only release notes for the tag; automatic source archive is sufficient. No binary attachment.
- The release notes must say same-PC owner-tested, experimental, no clean-machine guarantee, no public installers. Direct developers to the build and security docs.

## Binary release is separate

- Complete documented third-party binary compliance, native library provenance and notices, redistribution permissions, clean Windows and native onboarding, security review and packaging/signing checks. Test the actual final bundle and installer with notices included.
- Publish no executable, installer or IPA until those checks are complete and the owner approves distribution.
