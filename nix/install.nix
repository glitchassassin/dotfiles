# `nix run .#install -- <host>`: installs a devbox from inside the NixOS
# installer ISO, so nothing has to reach the VM over the network.
#
#   1. partitions and formats the disk (disko), after asking
#   2. installs NixOS, building straight onto the new disk
#   3. sets jon's console password, clones these dotfiles and tpm into /home/jon
#   4. logs the new box into Tailscale (QR code, or $TS_AUTHKEY), keeping the
#      node's state on the new disk so it boots already on the tailnet
{
  pkgs,
  self,
  hosts, # nixosConfigurations for this platform
}:
let
  inherit (pkgs) lib;
  repo = "glitchassassin/dotfiles";
  rev = self.rev or "";

  hostCase = lib.concatStrings (
    lib.mapAttrsToList (name: host: ''
      ${name})
        hostname=${lib.escapeShellArg host.config.networking.hostName}
        disk=${lib.escapeShellArg host.config.devbox.disk}
        disko=${host.config.system.build.diskoScript}
        ;;
    '') hosts
  );
in
pkgs.writeShellApplication {
  name = "devbox-install";
  runtimeInputs = with pkgs; [
    coreutils
    gawk
    git
    nixos-install-tools
    util-linux
    tailscale
  ];
  text = ''
    usage() {
      cat <<EOF
    Usage: sudo devbox-install <host>
    Hosts for this machine: ${lib.concatStringsSep " " (lib.attrNames hosts)}

    Erases the host's disk, installs NixOS on it and logs it into Tailscale.
    Prints a QR code to log in with, or set TS_AUTHKEY to use an auth key.
    EOF
    }

    case "''${1:-}" in
    ${hostCase}
      *) usage; exit 1 ;;
    esac
    host=$1

    if [[ $EUID -ne 0 ]]; then
      echo "Run as root: sudo $0 $host" >&2
      exit 1
    fi

    step() { printf '\n\033[1m==> %s\033[0m\n' "$*"; }

    step "Partitioning $disk"
    if [[ ! -b $disk ]]; then
      echo "$disk doesn't exist here. Set devbox.disk in nix/hosts/ to one of:" >&2
      lsblk -dno PATH,SIZE,MODEL >&2
      exit 1
    fi
    lsblk -o NAME,SIZE,TYPE,MODEL "$disk"
    read -rp "Erase everything on $disk and install $host? Type 'yes': " answer
    [[ $answer == yes ]] || { echo "Aborted."; exit 1; }
    "$disko"

    step "Installing NixOS ($host)"
    # Copy the flake out of the store: nixos-install builds into /mnt's store,
    # and a /nix/store path there would be read from the wrong store.
    flake=$(mktemp -d)
    cp -r ${self}/. "$flake"
    chmod -R u+w "$flake"
    nixos-install --flake "$flake#$host" --no-root-passwd --no-channel-copy \
      --option extra-substituters https://cache.numtide.com \
      --option extra-trusted-public-keys niks3.numtide.com-1:DTx8wZduET09hRmMtKdQDxNNthLQETkc/yaX7M4qK0g=

    step "Setting jon's password"
    echo "Used for console login and as a fallback; SSH stays key-only."
    until nixos-enter --root /mnt -c '/nix/var/nix/profiles/system/sw/bin/passwd jon'; do
      echo "Try again."
    done

    step "Cloning dotfiles into /home/jon"
    # Done here because the box may not have network yet when Home Manager
    # first activates at boot. Uses the branch this installer came from.
    home=/mnt/home/jon
    url=https://github.com/${repo}.git
    branch=$(git ls-remote --heads "$url" | awk -v rev=${lib.escapeShellArg rev} \
      '$1 == rev { sub("refs/heads/", "", $2); print $2; exit }')
    mkdir -p "$home/repos" "$home/.tmux/plugins"
    git clone ''${branch:+--branch "$branch"} "$url" "$home/repos/dotfiles"
    git -C "$home/repos/dotfiles" remote set-url --push origin git@github.com:${repo}.git
    git clone https://github.com/tmux-plugins/tpm "$home/.tmux/plugins/tpm"
    chown -R 1000:100 "$home" # jon:users (uid pinned in devbox.nix)

    step "Logging $hostname into Tailscale"
    state=/mnt/var/lib/tailscale
    install -d -m 700 "$state"
    run=$(mktemp -d)
    tailscaled --state="$state/tailscaled.state" --statedir="$state" \
      --socket="$run/tailscaled.sock" --tun=userspace-networking \
      >"$run/tailscaled.log" 2>&1 &
    tailscaled_pid=$!
    trap 'kill "$tailscaled_pid" 2>/dev/null || true' EXIT
    for _ in $(seq 50); do
      [[ -S $run/tailscaled.sock ]] && break
      sleep 0.2
    done
    ts() { tailscale --socket="$run/tailscaled.sock" "$@"; }
    if [[ -n ''${TS_AUTHKEY:-} ]]; then
      ts up --auth-key="$TS_AUTHKEY" --hostname="$hostname"
    else
      echo "Scan the QR code or open the link to add $hostname to your tailnet."
      ts up --qr --hostname="$hostname"
    fi
    # Stop the daemon without `tailscale down`, which would be saved in the
    # state and keep the installed box offline.
    kill "$tailscaled_pid"
    wait "$tailscaled_pid" || true

    step "Done"
    cat <<EOF
    Remove the installer ISO from the VM, then reboot. Once it's up:
      ssh jon@$hostname
    EOF
  '';
}
