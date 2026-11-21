# Importing paperless-ngx into papra

`imperishable-night/paperless-to-papra.py` copies paperless-ngx's
documents into a papra organization from a paperless-ngx export. It
replaces papra's own `papra import paperless`, which names each document
by its filename and drops dates and notes. The script carries over the
following:

| paperless-ngx | papra |
| --- | --- |
| Newest version's original file | The document's file |
| Title | Name, or the filename when the title is blank |
| Created date | Document date |
| Notes, oldest first | Notes |
| Tags, correspondent, and document type | Tags, merged by name |

Trashed documents and notes stay behind, and so do custom fields, which
the script counts in a warning. papra extracts each document's text
itself instead of taking paperless-ngx's OCR.

## Run the import

Run the script from a machine on the tailnet, in the dev shell, which
has the Python it needs.

1. Export paperless-ngx on imperishable-night:

   ```sh
   sudo podman exec paperless-ngx document_exporter /usr/src/paperless/export \
     --zip --zip-name paperless --no-archive --no-thumbnail
   ```

2. Copy the export down. The directory is readable only by the
   container's user.

   ```sh
   ssh imperishable-night sudo cat \
     /var/lib/paperless-ngx/export/paperless.zip > paperless.zip
   ```

3. In papra, create an API key with `documents:create`,
   `documents:update`, `tags:create`, and `tags:read`. Copy the
   organization ID, the `org_...` in the organization's URL.
4. Check the export. A dry run lists anything papra can't hold, such as
   a tag name over 64 characters or notes over 2,048, without writing
   to papra.

   ```sh
   imperishable-night/paperless-to-papra.py paperless.zip \
     --org org_... --dry-run
   ```

5. Import:

   ```sh
   PAPRA_API_KEY=... imperishable-night/paperless-to-papra.py paperless.zip --org org_...
   ```

   Progress goes to `paperless.zip.papra-state.json`. Rerun the same
   command to retry failed documents; finished ones are skipped.
6. Delete `paperless.zip` and its state file locally, delete the zip
   from `/var/lib/paperless-ngx/export`, and revoke the API key. Without
   `--passphrase`, the export holds mail account passwords and login
   tokens in plaintext.

## Limits that can fail documents

papra rejects files over `DOCUMENT_STORAGE_MAX_UPLOAD_SIZE`, which
`containers.nix` raises from the 25 MiB default to 100 MiB, and stops
creating tags at `MAX_TAGS_PER_ORGANIZATION`, 200 by default. An
oversized file shows up as a broken pipe, since papra closes the
connection before the upload finishes. The script creates every tag
before uploading, so the tag limit fails the run before any document
goes in. papra also rejects a file it already has, compared by
SHA-256; the script reports those documents without their metadata.
