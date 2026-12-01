# ===========================================================================
# run_tb_kuz_top.do  --  compile and run tb_kuz_top in ModelSim ALTERA 6.5b
#
# Usage: copy to your "sim" folder and run from there:   do run_tb_kuz_top.do
# Edit the paths and file names in the first block to match your project.
# The script lists missing files and stops BEFORE compiling.
# Every file is compiled by a SEPARATE vlog call: a syntax error in one file
# then cannot break the parsing of the following files (ModelSim 6.5b does
# that when several files are given to one vlog call). The script prints the
# list of files that failed and starts the simulation only if all compiled.
# The whole console is also saved by ModelSim to the file "transcript" in the
# sim folder. Send that file (or the console text) after the run.
# ===========================================================================

# Batch: vsim -c -do run_tb_kuz_top.do
if {[batch_mode]} {
    onerror {quit -code 1 -f}
    onbreak {resume}
}

# ---- 1. paths and file names (edit here) -----------------------------------
set RTL        ".."
set GEN        ".."
set PKG_FILE   "kuznechik_regs_pkg_v6.sv"
set REGS_FILE  "kuznechik_regs_v6.sv"
set WRAP_FILE  "kyznechik_regs_v6_wrapper.sv"
set INTF_FILE  "avalon_mm_intf.sv"
set TB_FILE    "tb_kuz_top.sv"
# folder with the test vector files (blocks_in.hex and the three blocks_out files);
# they are copied to the sim folder because the testbench reads them by name
set VEC        ".."
set VEC_FILES  [list blocks_in.hex blocks_out_gost.hex blocks_out_k1.hex blocks_out_k2.hex]
set TOP_TB     "tb_kuz_top"

# compile order matters: packages and the interface first, top and testbench last
set FILES [list \
    $RTL/kuz_tables_pkg.sv \
    $RTL/kuz_xor.sv \
    $RTL/kuz_s_perm.sv \
    $RTL/kuz_l_perm.sv \
    $RTL/kuz_round.sv \
    $RTL/kuz_encrypt.sv \
    $RTL/kuz_reg_en.sv \
    $RTL/kuz_shift_reg.sv \
    $RTL/kuz_key_schedule.sv \
    $RTL/kuz_cipher.sv \
    $RTL/ram.sv \
    $RTL/fifo.sv \
    $RTL/shrg_delay.sv \
    $GEN/$PKG_FILE \
    $GEN/$INTF_FILE \
    $GEN/$REGS_FILE \
    $GEN/$WRAP_FILE \
    $RTL/kuz_ctrl_mem.sv \
    $RTL/kuz_top.sv \
    $RTL/$TB_FILE ]

# ---- 2. check that all files exist -----------------------------------------
set missing 0
foreach f $FILES {
    if {![file exists $f]} {
        echo "MISSING FILE: $f"
        incr missing
    }
}

if {$missing > 0} {
    echo "-------------------------------------------------------------"
    error "$missing file(s) not found. Fix the paths at the top of run_tb_kuz_top.do"
    echo "-------------------------------------------------------------"
} else {

    # ---- 2b. pre-flight: 'generate for (int ...)' is not accepted by 6.5b ------
    foreach f $FILES {
        set fh [open $f r]
        set content [read $fh]
        close $fh
        if {[regexp {generate[ \t\r\n]+for[ \t]*\([ \t]*int[ \t]} $content]} {
            echo "WARNING: $f uses 'generate for (int ...)': not supported by ModelSim 6.5b. Use 'genvar i;' (see the fixed kuz_encrypt.sv)."
        }
    }

    # ---- 3. memfile.dat (128 lines) is read by ram.sv ($readmemh) from the sim folder
    set need_mem 1
    if {[file exists memfile.dat]} {
        set fh [open memfile.dat r]
        set mem_text [read $fh]
        close $fh
        if {[llength [split [string trim $mem_text] "\n"]] >= 128} {
            set need_mem 0
        }
    }
    if {$need_mem} {
        set fp [open memfile.dat w]
        for {set i 0} {$i < 128} {incr i} {
            puts $fp "00000000000000000000000000000000"
        }
        close $fp
        echo "memfile.dat (re)created: 128 words x 128 bit"
    }

    # ---- 3b. test vectors for the testbench: copy to the sim folder ------------
    foreach vf $VEC_FILES {
        if {![file exists $vf] && [file exists $VEC/$vf]} {
            file copy $VEC/$vf .
        }
        set fh [open $vf r]
        set count 0
        while {[gets $fh line] >= 0} {
            incr count
            if {![regexp {^[0-9a-fA-F]{32}$} $line]} {
                close $fh
                error "$vf line ${count}: expected 32 hex digits"
            }
        }
        close $fh
        if {$count != 128} {
            error "$vf has $count blocks, expected 128"
        }
    }

    # ---- 4. compile ----------------------------------------------------------
    catch {quit -sim}
    if {[file exists work]} {
        vdel -lib work -all
    }
    vlib work
    vmap work work

    set failed [list]
    foreach f $FILES {
        if {[catch {vlog -sv -work work $f} res]} {
            lappend failed $f
        }
    }

    if {[llength $failed] > 0} {
        echo "============================================================="
        echo "COMPILE FAILED in [llength $failed] file(s):"
        foreach f $failed {
            echo "    $f"
        }
        error "Fix the compile errors and run the script again."
        echo "Send the whole console text if you need help."
        echo "============================================================="
    } else {

    # ---- 5. simulate ---------------------------------------------------------
    vsim -novopt -t ps work.$TOP_TB

    # ---- 6. waves ------------------------------------------------------------
    add wave -divider TB
    add wave -noupdate /$TOP_TB/clk
    add wave -noupdate /$TOP_TB/rst_n
    add wave -noupdate -radix unsigned /$TOP_TB/cyc

    add wave -divider AVALON
    catch {add wave -noupdate -radix hexadecimal /$TOP_TB/avs/*}

    add wave -divider REGISTERS_TO_CORE
    add wave -noupdate /$TOP_TB/dut/cmd_ram_write
    add wave -noupdate -radix unsigned /$TOP_TB/dut/ram_addr_reg
    add wave -noupdate -radix hexadecimal /$TOP_TB/dut/text

    add wave -divider CONTROL
    add wave -noupdate -radix unsigned /$TOP_TB/dut/ctrl_inst/state
    add wave -noupdate /$TOP_TB/dut/soft_reset
    add wave -noupdate /$TOP_TB/dut/rst_core
    add wave -noupdate /$TOP_TB/dut/cmd_key_start
    add wave -noupdate /$TOP_TB/dut/cmd_block_start
    add wave -noupdate /$TOP_TB/dut/cmd_fifo_read
    add wave -noupdate /$TOP_TB/dut/busy
    add wave -noupdate /$TOP_TB/dut/done
    add wave -noupdate /$TOP_TB/dut/key_ok

    add wave -divider KEY_SCHEDULE
    add wave -noupdate /$TOP_TB/dut/key_start
    add wave -noupdate /$TOP_TB/dut/key_busy
    add wave -noupdate /$TOP_TB/dut/key_ready

    add wave -divider DATA_PATH
    add wave -noupdate /$TOP_TB/dut/ram_wren
    add wave -noupdate /$TOP_TB/dut/rd_req
    add wave -noupdate -radix unsigned /$TOP_TB/dut/rd_addr
    add wave -noupdate -radix unsigned /$TOP_TB/dut/ctrl_inst/rd_cnt
    add wave -noupdate -radix unsigned /$TOP_TB/dut/ctrl_inst/res_cnt
    add wave -noupdate /$TOP_TB/dut/ram_valid
    add wave -noupdate -radix hexadecimal /$TOP_TB/dut/ram_q
    add wave -noupdate /$TOP_TB/dut/cipher_valid
    add wave -noupdate -radix hexadecimal /$TOP_TB/dut/cipher_data

    add wave -divider FIFO
    add wave -noupdate /$TOP_TB/dut/fifo_empty
    add wave -noupdate /$TOP_TB/dut/fifo_full
    add wave -noupdate /$TOP_TB/dut/fifo_rd_en
    add wave -noupdate /$TOP_TB/dut/fifo_valid
    add wave -noupdate -radix hexadecimal /$TOP_TB/dut/fifo_data

    add wave -divider ERRORS
    add wave -noupdate /$TOP_TB/dut/err_cmd_busy
    add wave -noupdate /$TOP_TB/dut/err_key_not_ready
    add wave -noupdate /$TOP_TB/dut/err_empty_fifo
    add wave -noupdate /$TOP_TB/dut/err_full_fifo

    # ---- 7. run: the testbench ends with $stop and prints [SUM] RESULT ------
    run -all
    if {[batch_mode]} {
        if {[examine -unsigned /$TOP_TB/test_passed] != 1} {
            quit -code 1 -f
        }
        quit -code 0 -f
    }
    wave zoom full
    echo "Done. Send the whole console text or the file 'transcript' from this folder."
    }
}
