# env: RUN, TOP, LIBDIR, CORNER (tt_025C_1v80 | ss_100C_1v60), VCD (optional)
read_liberty $::env(LIBDIR)/sky130_fd_sc_hd__$::env(CORNER).lib
read_verilog $::env(RUN)/final/nl/$::env(TOP).nl.v
link_design $::env(TOP)
read_sdc $::env(RUN)/final/sdc/$::env(TOP).sdc
read_spef $::env(RUN)/final/spef/nom/$::env(TOP).nom.spef
puts "## reg2reg"
report_checks -path_delay max -digits 4 -from [all_registers -clock_pins] -to [all_registers -data_pins]
report_clock_min_period
if {[info exists ::env(VCD)]} { read_vcd -scope tb_power/dut $::env(VCD); puts "## vcd power"; report_activity_annotation }
report_power -digits 5
