{ pkgs, ... }:

{
  imports = [
    ./stefan/user.nix
    ./stefan/base.nix
    ./stefan/packages.nix
    ./stefan/development/cpp.nix
    ./stefan/programs/git.nix
    ./stefan/programs/ssh.nix
    ./stefan/programs/docker.nix
    ./stefan/services/syncthing.nix
  ];

  # Patch for SSH agent forwarding in WSL2.
  home-manager.users.stefan = {
    home.packages = [ pkgs.socat ];

    programs.bash.initExtra = ''
      if [[ -n "$WSL_INTEROP" && -n "$XDG_RUNTIME_DIR" ]]; then
        export SSH_AUTH_SOCK="$XDG_RUNTIME_DIR/windows-ssh-agent.sock"

        if ! "${pkgs.iproute2}/bin/ss" -H -xl | "${pkgs.gnugrep}/bin/grep" -Fq -- "$SSH_AUTH_SOCK"; then
          if ! command -v npiperelay.exe >/dev/null 2>&1; then
            printf 'npiperelay.exe is not available in PATH; Windows SSH agent relay was not started\n' >&2
          elif ! "${pkgs.util-linux}/bin/flock" --wait 5 --close \
            "$XDG_RUNTIME_DIR/windows-ssh-agent.lock" \
            "${pkgs.bash}/bin/bash" -c '
              socket=$1
              if ! "$2" -H -xl | "$3" -Fq -- "$socket"; then
                rm -f "$socket"
                "$4" "$5" \
                  UNIX-LISTEN:"$socket",fork \
                  EXEC:"npiperelay.exe -ei -s //./pipe/openssh-ssh-agent",nofork \
                  >/dev/null 2>&1 &
                relay_pid=$!
                ready=0
                for _ in {1..50}; do
                  if "$2" -H -xl | "$3" -Fq -- "$socket"; then
                    ready=1
                    break
                  fi
                  if ! kill -0 "$relay_pid" 2>/dev/null; then
                    break
                  fi
                  sleep 0.1
                done
                if (( ready == 0 )); then
                  printf "Windows SSH agent relay failed to create socket: %s\n" "$socket" >&2
                fi
              fi
            ' _ "$SSH_AUTH_SOCK" \
            "${pkgs.iproute2}/bin/ss" \
            "${pkgs.gnugrep}/bin/grep" \
            "${pkgs.coreutils}/bin/nohup" \
            "${pkgs.socat}/bin/socat"; then
            printf 'Could not acquire lock to start Windows SSH agent relay\n' >&2
          fi
        fi
      fi
    '';
  };
}
