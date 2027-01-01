#!/usr/bin/env bash
# usage: run_sta.sh <run dir> <top> <corner> [vcd]
S=$(ls -d /nix/store/*-opensta/bin/sta | head -1)
export LIBDIR=~/.ciel/ciel/sky130/versions/8afc8346a57fe1ab7934ba5a6056ea8b43078e71/sky130A/libs.ref/sky130_fd_sc_hd/lib
export RUN=$1 TOP=$2 CORNER=$3; [ -n "$4" ] && export VCD=$4
$S -no_splash -exit "$(dirname "$0")/post_route.tcl" 2>&1 | grep -v Warning
