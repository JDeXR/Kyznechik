vlib work
vlog ../kuz_tables_pkg.sv
vlog ../kuz_xor.sv
vlog ../kuz_s_perm.sv
vlog ../kuz_l_perm.sv
vlog ../kuz_round.sv
vlog ../tb_kuz_round.sv

vsim -c work.tb_kuz_round



# Группировка сигналов по папкам-модулям
add wave -group "TESTBENCH (Top)"     -hex /tb_kuz_round/*
add wave -group "KUZ_ROUND (DUT)"     -hex /tb_kuz_round/dut/*
add wave -group "XOR (XOR)"           -hex /tb_kuz_round/dut/kuz_xor_inst/*
add wave -group "S_PERM (SubBytes)"   -hex /tb_kuz_round/dut/kuz_s_perm_inst/*
add wave -group "L_PERM (Linear)"     -hex /tb_kuz_round/dut/kuz_l_perm_inst/*

radix -hexadecimal


run -a

wave zoom full