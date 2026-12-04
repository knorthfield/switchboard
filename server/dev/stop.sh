#!/bin/zsh
# Stops the development server stack.
cd "${0:A:h}"
for pid_file in .run/*.pid(N); do
  kill $(<$pid_file) 2>/dev/null
  rm $pid_file
done
exit 0
