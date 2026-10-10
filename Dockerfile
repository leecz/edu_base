# 构建阶段
ARG ELIXIR_VERSION=1.20.4
ARG OTP_VERSION=28.3
ARG DEBIAN_VERSION=trixie-20251020-slim

FROM docker.io/hexpm/elixir:${ELIXIR_VERSION}-erlang-${OTP_VERSION}-debian-${DEBIAN_VERSION} AS builder

RUN apt-get update \
  && apt-get install -y --no-install-recommends build-essential git \
  && rm -rf /var/lib/apt/lists/*

WORKDIR /app

RUN mix local.hex --force && mix local.rebar --force

ENV MIX_ENV=prod

COPY mix.exs mix.lock ./
RUN mix deps.get --only prod && mix deps.compile

COPY config/config.exs config/prod.exs config/
COPY priv priv
COPY lib lib
COPY assets assets

RUN mix assets.setup && mix assets.build && mix compile

COPY config/runtime.exs config/
RUN mix release

# 运行阶段
FROM docker.io/debian:${DEBIAN_VERSION} AS runtime

RUN apt-get update \
  && apt-get install -y --no-install-recommends libstdc++6 openssl libncurses6 locales ca-certificates \
  && rm -rf /var/lib/apt/lists/*

RUN sed -i '/en_US.UTF-8/s/^# //g' /etc/locale.gen && locale-gen
ENV LANG=en_US.UTF-8 LANGUAGE=en_US:en LC_ALL=en_US.UTF-8

WORKDIR /app
RUN chown nobody /app

ENV MIX_ENV=prod PHX_SERVER=true

COPY --from=builder --chown=nobody:root /app/_build/prod/rel/edu_base ./

USER nobody

EXPOSE 4000

CMD ["/app/bin/edu_base", "start"]
