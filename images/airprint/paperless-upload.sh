#!/bin/sh
# ippeveprinter -c hook: argv[1] is the spooled document, CONTENT_TYPE its MIME
# type, IPP_JOB_NAME the job's name. Uploads it to paperless; a non-zero exit
# aborts the job, so the sender sees the failure.
set -eu

: "${PAPERLESS_URL:?}" "${PAPERLESS_USER:?}" "${PAPERLESS_PASSWORD:?}"

doc=$1
type=${CONTENT_TYPE:-application/pdf}
title=${IPP_JOB_NAME:-}
tmp=

cleanup() { if [ -n "$tmp" ]; then rm -f "$tmp"; fi; }
trap cleanup EXIT

case "$type" in
  application/pdf) ext=pdf ;;
  image/jpeg) ext=jpg ;;
  image/urf)
    # Apple raster from devices that didn't send PDF
    tmp=$(mktemp /tmp/job-XXXXXX.pdf)
    CONTENT_TYPE=image/urf /usr/lib/cups/filter/rastertopdf 1 airprint "$title" 1 "" "$doc" >"$tmp"
    doc=$tmp
    type=application/pdf
    ext=pdf
    ;;
  *)
    echo "ERROR: unsupported document format $type" >&2
    exit 1
    ;;
esac

# a job name like "Receipt.pdf" or "Safari - Page" becomes the document title
title=$(printf '%s' "$title" | sed -e 's/\.[A-Za-z0-9]\{1,4\}$//')
[ -n "$title" ] || title="AirPrint $(date -u +%Y-%m-%d\ %H:%M:%S)"

# paperless can't take an owner on upload: a workflow matching this file name
# (airprint-<owner>.*) assigns the document to PAPERLESS_OWNER's account
upload_name=airprint${PAPERLESS_OWNER:+-$PAPERLESS_OWNER}

echo "INFO: uploading \"$title\" ($type) to paperless" >&2
curl --fail-with-body --silent --show-error --max-time 120 \
  --user "$PAPERLESS_USER:$PAPERLESS_PASSWORD" \
  --form "document=@$doc;type=$type;filename=$upload_name.$ext" \
  --form-string "title=$title" \
  "$PAPERLESS_URL/api/documents/post_document/" >&2
echo >&2
