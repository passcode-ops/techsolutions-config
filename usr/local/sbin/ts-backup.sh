#!/bin/bash
set -e
umask 077
mkdir -p /backup/daily /backup/weekly
FILE=/backup/daily/ts-$(date +%F).tar.gz
tar -czf "$FILE" /etc /home /srv/samba /var/www /var/lib/samba /var/lib/grafana || [ $? -eq 1 ]
[ "$(date +%u)" = 7 ] && cp "$FILE" /backup/weekly/
ls -1t /backup/daily/*.tar.gz | tail -n +8 | xargs -r rm
ls -1t /backup/weekly/*.tar.gz 2>/dev/null | tail -n +5 | xargs -r rm
echo "$(date) backup OK: $FILE"
