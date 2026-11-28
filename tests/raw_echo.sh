#!/bin/sh

# Emulate something like ssh(1): the tty is in raw mode and echo comes from our
# side, one character at a time as it would from a remote host.  Each line we get
# is reported back with any control characters made visible.  A TAB pretends to
# complete the word, as a shell's line editor would.
cr=$(printf '\r')
tab=$(printf '\t')
eot=$(printf '\004')

stty raw -echo
printf "> "

line=""
while :; do
	c=$(dd bs=1 count=1 2>/dev/null)
	case "$c" in
	"$cr")
		printf '\r\ngot:%s\r\n> ' "$(printf '%s' "$line" | cat -v)"
		line=""
		;;
	"$tab")
		printf 'te '
		line="${line}te "
		;;
	"$eot"|"")
		break
		;;
	*)
		printf '%s' "$c"
		line="$line$c"
		;;
	esac
done

stty -raw echo
