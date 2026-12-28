# infopls, an ULTRA lightweight EXTREMELY small file-sized system info tool for linux, it works on every distro and is non-vibe-coded
# great for: EXTREMELY limited setups, like 90s computers or floppy installs, and also great for average users!
export LC_ALL=C
PATH=$PATH:/usr/sbin:/sbin

if [ "${0##*/}" != infopls ]; then
    [ -f "$0" ] || { echo "Save this as a file, then: sh infopls.sh"; exit 1; }
    S=
    if [ "$(id -u)" != 0 ]; then
        for c in sudo doas; do command -v $c >/dev/null && { S=$c; break; }; done
    fi
    d=/usr/local/bin
    case ":$PATH:" in
        *":$d:"*) $S mkdir -p $d && $S cp "$0" $d/infopls && $S chmod 755 $d/infopls || d= ;;
        *) d= ;;
    esac
    if [ -z "$d" ]; then
        d=$HOME/.local/bin
        mkdir -p "$d" && cp "$0" "$d/infopls" && chmod 755 "$d/infopls" || exit 1
    fi
    echo "Installed: $d/infopls"
    case ":$PATH:" in *":$d:"*) ;; *) echo "Add $d to your PATH to run 'infopls'." ;; esac
    exec "$d/infopls"
fi

if [ "$1" = --uninstall ]; then
    rm -f "$0" 2>/dev/null || sudo rm -f "$0" 2>/dev/null || doas rm -f "$0"
    [ -e "$0" ] || echo "infopls removed"
    exit
fi

[ -t 1 ] && { B=$(printf '\033[1;36m'); N=$(printf '\033[0m'); }
row() { printf '%s%-8s%s %s\n' "$B" "$1" "$N" "$2"; }
read1() { v=; [ -r "$1" ] && read -r v 2>/dev/null <"$1"; }
cpustat() { awk '/^cpu /{t=0; for(i=2;i<=9;i++) t+=$i; print t, $5+$6; exit}' /proc/stat; }

# user and distro
row User "${SUDO_USER:-$(id -un)}@$(uname -n)"
os=$(for f in /etc/os-release /usr/lib/os-release; do
    [ -r $f ] && { . $f; echo "$PRETTY_NAME"; break; }; done)
row Distro "${os:-Linux}"
row Kernel "$(uname -r)"

# cpu name and usage
cpu=$(awk -F': *' '/^model name/{print $2; exit}' /proc/cpuinfo)
[ -n "$cpu" ] || cpu=$(lscpu 2>/dev/null | awk -F': *' '/^Model name/{print $2; exit}')
a=$(cpustat); sleep 0.2 2>/dev/null || sleep 1; b=$(cpustat)
use=$(echo "$a $b" | awk '{t=$3-$1; if(t>0) printf "%d", 100*(t-($4-$2))/t; else print 0}')
row CPU "${cpu:-$(uname -m)}"
row "CPU use" "$use%"

# gpu name
gpu=$(lspci 2>/dev/null | awk -F': ' '/VGA|3D controller|Display controller/{print $2}')
if [ -z "$gpu" ]; then
    for c in /sys/class/drm/card*; do
        read1 $c/device/vendor
        case $v in
            0x10de) g=NVIDIA ;; 0x1002) g=AMD ;; 0x8086) g=Intel ;;
            0x1af4) g=Virtio ;; 0x15ad) g=VMware ;; *) continue ;;
        esac
        case $c in *-*) continue ;; esac
        gpu="$gpu$g graphics
"
    done
fi
echo "${gpu:-unknown}" | while read -r g; do [ -n "$g" ] && row GPU "$g"; done

# gpu usage
gu=
for f in /sys/class/drm/card*/device/gpu_busy_percent; do
    read1 "$f"; [ -n "$v" ] && gu="$gu$v% "
done
if command -v nvidia-smi >/dev/null; then
    n=$(nvidia-smi --query-gpu=utilization.gpu --format=csv,noheader,nounits 2>/dev/null) &&
        for v in $n; do gu="$gu$v% "; done
fi
row "GPU use" "${gu:-not reported by driver}"

# ram, swap, disk
awk '{m[$1]=$2}
function r(n,u,t){ printf "%.1f / %.1f GiB (%d%%)\n", u/1048576, t/1048576, 100*u/t }
END{
    a=m["MemAvailable:"]; if(a=="") a=m["MemFree:"]+m["Buffers:"]+m["Cached:"]
    t=m["MemTotal:"]; r("RAM",t-a,t)
    s=m["SwapTotal:"]; if(s>0) r("Swap",s-m["SwapFree:"],s); else print "none"
}' /proc/meminfo | { read -r ram; read -r swap; row RAM "$ram"; row Swap "$swap"; }
row Disk "$(df -Pk "${HOME:-/}" | awk 'NR==2{printf "%.1f / %.1f GiB (%s)", $3/1048576, $2/1048576, $5}')"

# battery (laptop) or power supply (pc)
bat=
for p in /sys/class/power_supply/*; do
    read1 $p/type; [ "$v" = Battery ] || continue
    read1 $p/scope; [ "$v" = Device ] && continue   # mouse, keyboard etc.
    read1 $p/capacity; [ -n "$v" ] || continue
    pc=$v; read1 $p/status
    row Battery "$pc% ($v)"; bat=1
done
if [ -z "$bat" ]; then
    psu="AC power (PSU model not reported)"
    for h in /sys/class/hwmon/hwmon*; do
        read1 $h/name; [ "$v" = corsairpsu ] || continue
        read1 $h/power1_input
        psu="Corsair PSU${v:+, drawing $((v / 1000000)) W}"
    done
    row Power "$psu"
fi
