# Justified code coverage exclusions for the DUT (ahb_lite_slave). One reason per line.
# Expects the Tcl variable SRC = full path of RTL/AHB_lite_slave.sv (set by apply_exclusions.sh).
coverage exclude -du ahb_lite_slave -togglenode {unused} -comment {constant 0 lint helper: the reduction AND with a literal 0 can never toggle}
coverage exclude -du ahb_lite_slave -togglenode {HBURST}  -comment {HBURST is an input the slave does not use (design spec: connected, not used)}
coverage exclude -srcfile $SRC -line 81 -code bc -comment {defensive guard: on a legal bus HREADY is low in this slave data phase only while wait_cnt != 0, so the zero case cannot occur}
