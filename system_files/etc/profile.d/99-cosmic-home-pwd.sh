# Normalize /var/home/<user> -> /home/<user> on Fedora Atomic / bootc images
# where /home is a symlink to /var/home and COSMIC Terminal spawns with
# canonical getcwd() ($PWD=/var/home/<user>) while $HOME=/home/<user>.
case "$-" in
  *i*)
    case "${HOME}:${PWD}" in
      /home/*:/var/home/*)
        _cosmic_logical_pwd="${PWD#/var}"
        case "${_cosmic_logical_pwd}" in
          "${HOME}"|"${HOME}"/*)
            cd -L "${_cosmic_logical_pwd}" 2>/dev/null || true
            ;;
        esac
        unset _cosmic_logical_pwd
        ;;
    esac
    ;;
esac
