# Programs the team shares, after everything else on the PATH. Last on
# purpose: a program put there can add a command for everyone, and can never
# take the place of one the system or the person already has.
case ":$PATH:" in
  *:/srv/team/bin:*) ;;
  *) PATH="$PATH:/srv/team/bin" ;;
esac
export PATH
