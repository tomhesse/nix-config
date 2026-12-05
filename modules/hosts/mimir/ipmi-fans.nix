{ self, ... }:
{
  configurations.nixos.mimir.module =
    { lib, pkgs, ... }:
    let
      fanMode = 1;

      baseDuty = 30;
      fallbackDuty = 60;
      hysteresis = 5;

      curve = [
        {
          temp = 80;
          duty = 45;
        }
        {
          temp = 86;
          duty = 65;
        }
        {
          temp = 90;
          duty = 100;
        }
      ];

      lowerNonRecoverable = 100;
      lowerCritical = 200;
      lowerNonCritical = 300;

      zones = [
        "0x00"
        "0x01"
      ];

      fans = [
        "FAN1"
        "FAN2"
        "FAN3"
        "FANA"
      ];

      ipmitool = "${pkgs.ipmitool}/bin/ipmitool";

      ladder = lib.concatMapStringsSep "\n" (
        s: ''if [ "$lt" -ge ${toString s.temp} ]; then lv=${toString s.duty}; fi''
      ) curve;
    in
    {
      imports = [ self.modules.nixos.notify-failure ];

      boot.kernelModules = [
        "ipmi_devintf"
        "ipmi_si"
      ];

      environment.systemPackages = [ pkgs.ipmitool ];

      systemd = {
        services.ipmi-fans = {
          description = "Drive the fan duty cycle from a temperature curve";
          wantedBy = [ "multi-user.target" ];
          after = [ "systemd-modules-load.service" ];
          onFailure = [ "notify-failure@%N.service" ];
          path = [ pkgs.gawk ];

          unitConfig.ConditionPathExists = "/dev/ipmi0";

          # No RemainAfterExit: the timer cannot restart a oneshot that stays active.
          serviceConfig.Type = "oneshot";

          script = ''
            set -eu

            raw() { ${ipmitool} raw "$@" | tr -d ' \n'; }

            set_duty() {
              for zone in ${lib.concatStringsSep " " zones}; do
                ${ipmitool} raw 0x30 0x70 0x66 0x01 "$zone" "$(printf '0x%x' "$1")" >/dev/null
              done
            }

            ladder() {
              lt=$1
              lv=${toString baseDuty}
              ${ladder}
              echo "$lv"
            }

            mode=$(raw 0x30 0x45 0x00)
            if [ "$((0x$mode))" -ne ${toString fanMode} ]; then
              echo "fan mode is 0x$mode, pinning to 0x${lib.toHexString fanMode}"
              ${ipmitool} raw 0x30 0x45 0x01 0x${lib.toHexString fanMode} >/dev/null
              sleep 3
            fi

            cur=$((0x$(raw 0x30 0x70 0x66 0x00 ${builtins.head zones})))

            # "No Reading" must never be parsed as a temperature of 0.
            temp=$(${ipmitool} sdr type Temperature 2>/dev/null | awk -F'|' '
              /CPU Temp|System Temp|Peripheral Temp/ {
                v = $5
                gsub(/ /, "", v)
                if (v !~ /NoReading/) {
                  gsub(/[^0-9]/, "", v)
                  if (v != "" && v + 0 > max) { max = v + 0 }
                }
              }
              END { print max + 0 }
            ')

            if [ -z "$temp" ] || [ "$temp" -le 0 ]; then
              echo "no usable temperature reading, falling back to ${toString fallbackDuty}%" >&2
              set_duty ${toString fallbackDuty}
              exit 1
            fi

            up=$(ladder "$temp")
            down=$(ladder "$((temp + ${toString hysteresis}))")

            if [ "$up" -gt "$cur" ]; then
              new=$up
            elif [ "$down" -lt "$cur" ]; then
              new=$down
            else
              new=$cur
            fi

            if [ "$new" -ne "$cur" ]; then
              echo "max temp ''${temp}C: duty $cur% -> $new%"
              set_duty "$new"
            fi

            if [ "$((0x$mode))" -ne ${toString fanMode} ] || [ "$cur" -eq 100 ]; then
              drifted() {
                ${ipmitool} sensor get "$1" 2>/dev/null \
                  | awk -F: \
                    -v lnr=${toString lowerNonRecoverable} \
                    -v lcr=${toString lowerCritical} \
                    -v lnc=${toString lowerNonCritical} '
                    /Lower Non-Recoverable/ { a = $2 + 0 }
                    /Lower Critical/        { b = $2 + 0 }
                    /Lower Non-Critical/    { c = $2 + 0 }
                    END { print (a == lnr && b == lcr && c == lnc) ? "no" : "yes" }
                  '
              }

              for fan in ${lib.concatStringsSep " " fans}; do
                if [ "$(drifted "$fan")" = "yes" ]; then
                  echo "setting $fan lower thresholds to ${toString lowerNonRecoverable}/${toString lowerCritical}/${toString lowerNonCritical}"
                  ${ipmitool} sensor thresh "$fan" lower \
                    ${toString lowerNonRecoverable} \
                    ${toString lowerCritical} \
                    ${toString lowerNonCritical} >/dev/null
                fi
              done
            fi
          '';
        };

        timers.ipmi-fans = {
          description = "Re-evaluate the fan curve";
          wantedBy = [ "timers.target" ];

          timerConfig = {
            OnBootSec = "1min";
            OnUnitActiveSec = "30s";
          };
        };
      };
    };
}
