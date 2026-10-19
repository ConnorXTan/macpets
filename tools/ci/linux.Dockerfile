# The Linux half of CI (.github/workflows/ci.yml) for `make check`: Ubuntu
# 24.04 like GitHub's runner, with both compilers the matrix uses. Built once
# and cached by Docker; runs natively (arm64) on Apple silicon, where GitHub's
# runner is x86_64.
FROM ubuntu:24.04
RUN apt-get update \
 && DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends build-essential clang make \
 && rm -rf /var/lib/apt/lists/*
