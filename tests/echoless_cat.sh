#!/bin/sh

# Emulate a password prompt: echo is disabled to read the password, then
# restored for the rest of the session.
stty -echo
printf "Password: "
read pw
stty echo
printf "\nGot %s\n" "$pw"
cat
