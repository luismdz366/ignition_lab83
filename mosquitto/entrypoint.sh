#!/bin/sh
set -e

PASSWD_FILE="/mosquitto/config/passwd"

: "${MQTT_USER:?MQTT_USER is required}"
: "${MQTT_PASS:?MQTT_PASS is required}"
: "${MQTT_USER2:?MQTT_USER2 is required}"
: "${MQTT_PASS2:?MQTT_PASS2 is required}"

if [ "$MQTT_USER" = "$MQTT_USER2" ]; then
    echo "MQTT_USER and MQTT_USER2 must be different" >&2
    exit 1
fi

umask 077
if [ ! -f "$PASSWD_FILE" ]; then
    mosquitto_passwd -c -b "$PASSWD_FILE" "$MQTT_USER" "$MQTT_PASS"
else
    mosquitto_passwd -b "$PASSWD_FILE" "$MQTT_USER" "$MQTT_PASS"
fi
mosquitto_passwd -b "$PASSWD_FILE" "$MQTT_USER2" "$MQTT_PASS2"

exec mosquitto -c /mosquitto/config/mosquitto.conf