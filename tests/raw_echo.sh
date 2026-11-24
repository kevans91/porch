#!/bin/sh

# Emulate something like ssh(1): the tty is in raw mode and echo comes from our
# side, one character at a time as it would from a remote host.
cr=$(printf '\r')
eot=$(printf '\004')

stty raw -echo
printf "> "

line=""
while :; do
	c=$(dd bs=1 count=1 2>/dev/null)
	case "$c" in
	"$cr")
		printf '\r\ngot:%s\r\n> ' "$line"
		line=""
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
