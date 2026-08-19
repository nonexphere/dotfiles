#!/usr/bin/env bash

set -euo pipefail

for name_file in /sys/class/hwmon/hwmon*/name; do
    [[ -r "$name_file" ]] || continue
    if [[ "$(<"$name_file")" == "coretemp" ]]; then
        hwmon_dir="$(dirname "$name_file")"
        for input_file in "$hwmon_dir"/temp*_input; do
            [[ -r "$input_file" ]] || continue
            millidegrees="$(<"$input_file")"
            if [[ "$millidegrees" =~ ^[0-9]+$ ]]; then
                printf '%d°C\n' "$((millidegrees / 1000))"
                exit 0
            fi
        done
    fi
done

printf 'N/A\n'
