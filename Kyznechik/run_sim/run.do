# ============================================================================
# run.do  --  компиляция и запуск тестбенчей проекта "Кузнечик" в ModelSim
#
# Запускать из папки sim (все .sv лежат на уровень выше: ../файл.sv).
#
# Какой тестбенч запустить - поменяйте значение TB ниже:
#   tb_kuz_round        - один раунд (X -> S -> L)
#   tb_kuz_encrypt      - 9 раундов + финальный XOR (ключи заданы в тестбенче)
#   tb_kuz_key_schedule - расчёт раундовых ключей K1..K10
#   tb_kuz_cipher       - вся система: ключ + блок -> шифртекст
#   all                 - по очереди все четыре (без волн, смотреть PASS/FAIL
#                         в консоли ModelSim)
# ============================================================================
set TB tb_kuz_cipher

vlib work

# --- Исходники (пакет с таблицами обязательно первым) ---
vlog ../kuz_tables_pkg.sv
vlog ../kuz_xor.sv
vlog ../kuz_s_perm.sv
vlog ../kuz_l_perm.sv
vlog ../kuz_reg_en.sv
vlog ../kuz_shift_reg.sv
vlog ../kuz_round.sv
vlog ../kuz_encrypt.sv
vlog ../kuz_key_schedule.sv
vlog ../kuz_cipher.sv

# --- Тестбенчи ---
vlog ../tb_kuz_round.sv
vlog ../tb_kuz_encrypt.sv
vlog ../tb_kuz_key_schedule.sv
vlog ../tb_kuz_cipher.sv

if {[string equal $TB "all"]} {

    # Прогон всех тестбенчей подряд
    foreach t {tb_kuz_round tb_kuz_encrypt tb_kuz_key_schedule tb_kuz_cipher} {
        echo "=============== $t ==============="
        vsim -c work.$t
        run -all
        quit -sim
    }
    echo "=============== all testbenches finished ==============="

} else {

    vsim -c work.$TB

    # Группировка сигналов по папкам-модулям
    switch $TB {

        tb_kuz_round {
            add wave -group "TESTBENCH (Top)"     -hex /tb_kuz_round/*
            add wave -group "KUZ_ROUND (DUT)"     -hex /tb_kuz_round/dut/*
            add wave -group "XOR (XOR)"           -hex /tb_kuz_round/dut/kuz_xor_inst/*
            add wave -group "S_PERM (SubBytes)"   -hex /tb_kuz_round/dut/kuz_s_perm_inst/*
            add wave -group "L_PERM (Linear)"     -hex /tb_kuz_round/dut/kuz_l_perm_inst/*
        }

        tb_kuz_encrypt {
            add wave -group "TESTBENCH (Top)"     -hex /tb_kuz_encrypt/*
            add wave -group "KUZ_ENCRYPT (DUT)"   -hex /tb_kuz_encrypt/dut/*
            for {set i 1} {$i <= 9} {incr i} {
                add wave -group "ROUND $i"        -hex /tb_kuz_encrypt/dut/kuz_round${i}_inst/*
            }
            add wave -group "XOR FINAL (K10)"     -hex /tb_kuz_encrypt/dut/kuz_xor_final_inst/*
        }

        tb_kuz_key_schedule {
            add wave -group "TESTBENCH (Top)"     -hex /tb_kuz_key_schedule/*
            add wave -group "KEY_SCHEDULE (DUT)"  -hex /tb_kuz_key_schedule/dut/*
            add wave -group "XOR (a1 ^ Ci)"       -hex /tb_kuz_key_schedule/dut/kuz_xor_c_inst/*
            add wave -group "S_PERM (SubBytes)"   -hex /tb_kuz_key_schedule/dut/kuz_s_perm_inst/*
            add wave -group "L_PERM (Linear)"     -hex /tb_kuz_key_schedule/dut/kuz_l_perm_inst/*
            add wave -group "XOR (L ^ a0)"        -hex /tb_kuz_key_schedule/dut/kuz_xor_f_inst/*
        }

        tb_kuz_cipher {
            add wave -group "TESTBENCH (Top)"     -hex /tb_kuz_cipher/*
            add wave -group "KUZ_CIPHER (DUT)"    -hex /tb_kuz_cipher/dut/*
            add wave -group "KEY_SCHEDULE"        -hex /tb_kuz_cipher/dut/kuz_key_schedule_inst/*
            add wave -group "ENCRYPT"             -hex /tb_kuz_cipher/dut/kuz_encrypt_inst/*
        }

        default {
            echo "ERROR: unknown TB = $TB"
        }
    }

    radix -hexadecimal

    run -all

    wave zoom full
}
