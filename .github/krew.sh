#!/bin/sh
# writes the manifest that krew installs kubectl whatis with. usage: krew.sh v1.2.3 folder-with-the-archives
cat <<END
apiVersion: krew.googlecontainertools.github.com/v1alpha2
kind: Plugin
metadata:
  name: whatis
spec:
  version: $1
  homepage: https://github.com/Cole-Godfrey/whatis.nvim#in-kubectl
  shortDescription: Find what's wrong in a cluster and why
  description: |
    Finds everything that's wrong in a namespace or cluster and says why in plain
    words: pods that crash or wait, images that can't be pulled, failed probes and
    jobs, volumes, quotas, services that lead nowhere and more. It works without
    AI and only reads what kubectl get and kubectl logs return.

      kubectl whatis wrong -n shop

    It also writes a note behind each line of other commands that needs one:

      kubectl whatis get pods

    And it explains a single word, number or message:

      kubectl whatis CrashLoopBackOff
  platforms:
END
for file in "$2"/kubectl-whatis-*.tar.gz; do
  name=${file##*/}
  system=${name#kubectl-whatis-}
  system=${system%.tar.gz}
  end=
  [ "${system%-*}" = windows ] && end=.exe
  cat <<END
    - selector:
        matchLabels:
          os: ${system%-*}
          arch: ${system#*-}
      uri: https://github.com/Cole-Godfrey/whatis.nvim/releases/download/$1/$name
      sha256: $({ sha256sum "$file" 2>/dev/null || shasum -a 256 "$file"; } | cut -d ' ' -f 1)
      bin: kubectl-whatis$end
END
done
