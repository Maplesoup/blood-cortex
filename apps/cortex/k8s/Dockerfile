# Beside this have the commands `graft`, `cortex` and `capsule`, and `releases/` with what `graft build` has made. No token and no key goes in here.
# `bubblewrap` has to be 0.11 or later: `bwrap --version`.
FROM node:22-trixie-slim
RUN apt-get update && apt-get install -y --no-install-recommends bubblewrap git ripgrep procps ca-certificates && rm -rf /var/lib/apt/lists/* && npm install -g @anthropic-ai/claude-code
COPY graft cortex capsule k8s/start.sh /usr/local/bin/
COPY releases/ /app/
RUN chmod +x /usr/local/bin/*
USER 1000
WORKDIR /node
