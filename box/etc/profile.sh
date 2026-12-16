# Programs the team shares, after everything else on the PATH. Last on
# purpose: a program put there can add a command for everyone, and can never
# take the place of one the system or the person already has.
case ":$PATH:" in
  *:/srv/team/bin:*) ;;
  *) PATH="$PATH:/srv/team/bin" ;;
esac
export PATH

# A kernel update is installed and waits for a restart. Debian makes this
# file when it installs a kernel, and it is gone after the restart. Said only
# to a person at a terminal, never into the output of a command.
case $- in
  *i*)
    if [ -e /run/reboot-required ]; then
      case " $(id -nG) " in
        *" sudo "*) echo "team-box: security updates were applied and need a restart. Restart the box with: sudo reboot (this ends everyone's sessions)" ;;
        *) echo "team-box: security updates were applied and the box needs a restart. Ask an admin to restart it." ;;
      esac
    fi
    ;;
esac
