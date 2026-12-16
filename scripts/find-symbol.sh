#!/system/bin/sh
# find which stock vendor lib exports a symbol
PAT="${1:-SetHDRStatus}"
for l in /tmp/sv/lib64/*.so /tmp/sv/lib/*.so; do
  if readelf -sW "$l" 2>/dev/null | grep -q "$PAT"; then
    echo "OWNER: $l"
  fi
done
echo scan-done
