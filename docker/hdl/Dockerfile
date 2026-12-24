# RTL simulation, lint, formal and synthesis toolchain
FROM debian:trixie-slim
RUN apt-get update && apt-get install -y --no-install-recommends \
      iverilog verilator yosys z3 boolector gcc g++ make git ca-certificates \
      python3 python3-pip python3-dev python3-numpy python3-pytest python3-click \
 && rm -rf /var/lib/apt/lists/*
RUN pip3 install --break-system-packages --no-cache-dir cocotb==2.1.0
ARG SBY_REF=v0.52
RUN git clone --depth 1 --branch ${SBY_REF} https://github.com/YosysHQ/sby /tmp/sby \
 && make -C /tmp/sby install PREFIX=/usr/local && rm -rf /tmp/sby
# Debian's boolector (1.5.118, from 2013) cannot serve yosys-smtbmc, so z3 and cvc5 are the solvers.
RUN apt-get purge -y boolector && apt-get update \
 && apt-get install -y --no-install-recommends cvc5 opensta && rm -rf /var/lib/apt/lists/*
WORKDIR /work
