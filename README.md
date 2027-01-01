# TTG Transfer

Universal ephemeral file transfer for THETECHGUY.

Run from any working directory with `ttg-send` or provide a path such as `ttg-send .`, `ttg-send .\\release`, or `ttg-send .\\firmware.bin`.

The command packages the selected file/directory, uploads it without an account, prints the download link and QR endpoint, copies the link to the clipboard, writes a SHA-256 receipt, then removes the temporary archive.

V1 provider: qurl.sh. Current provider ceiling: 500 MB.

DXQT integration is an adapter boundary. V1 does not depend on an unfinished DXQT V9 release.
