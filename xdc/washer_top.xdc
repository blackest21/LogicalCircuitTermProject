## 드럼 세탁기 제어기 washer_top 핀 배치 (COMBO II-DLD, Spartan-7 xc7s75fgga484-1)
## 핀 이름은 "Xilinx S7 Pin Map.xlsx" 기준. 보드의 Clock Control Block에서 FPGA_CLK1을 1 MHz로 맞춘다.
## 이 파일은 tools 없이 손으로 고쳐도 된다. 포트 이름 = washer_top.v

set_property -dict {PACKAGE_PIN B6 IOSTANDARD LVCMOS33} [get_ports {clk}]   ;# FPGA_CLK1 = 1 MHz
create_clock -name sys_clk -period 1000.000 [get_ports clk]
set_property -dict {PACKAGE_PIN K4 IOSTANDARD LVCMOS33} [get_ports {key[0]}]   ;# KEY01
set_property -dict {PACKAGE_PIN N8 IOSTANDARD LVCMOS33} [get_ports {key[1]}]   ;# KEY02
set_property -dict {PACKAGE_PIN N4 IOSTANDARD LVCMOS33} [get_ports {key[2]}]   ;# KEY03
set_property -dict {PACKAGE_PIN N1 IOSTANDARD LVCMOS33} [get_ports {key[3]}]   ;# KEY04
set_property -dict {PACKAGE_PIN P6 IOSTANDARD LVCMOS33} [get_ports {key[4]}]   ;# KEY05
set_property -dict {PACKAGE_PIN N6 IOSTANDARD LVCMOS33} [get_ports {key[5]}]   ;# KEY06
set_property -dict {PACKAGE_PIN L5 IOSTANDARD LVCMOS33} [get_ports {key[6]}]   ;# KEY07
set_property -dict {PACKAGE_PIN J2 IOSTANDARD LVCMOS33} [get_ports {key[7]}]   ;# KEY08
set_property -dict {PACKAGE_PIN K2 IOSTANDARD LVCMOS33} [get_ports {key[8]}]   ;# KEY09
set_property -dict {PACKAGE_PIN L7 IOSTANDARD LVCMOS33} [get_ports {key[9]}]   ;# KEY10
set_property -dict {PACKAGE_PIN L1 IOSTANDARD LVCMOS33} [get_ports {key[10]}]   ;# KEY11
set_property -dict {PACKAGE_PIN K6 IOSTANDARD LVCMOS33} [get_ports {key[11]}]   ;# KEY12
set_property -dict {PACKAGE_PIN Y1 IOSTANDARD LVCMOS33} [get_ports {dip[0]}]   ;# DIP_SW1
set_property -dict {PACKAGE_PIN W3 IOSTANDARD LVCMOS33} [get_ports {dip[1]}]   ;# DIP_SW2
set_property -dict {PACKAGE_PIN U2 IOSTANDARD LVCMOS33} [get_ports {dip[2]}]   ;# DIP_SW3
set_property -dict {PACKAGE_PIN T1 IOSTANDARD LVCMOS33} [get_ports {dip[3]}]   ;# DIP_SW4
set_property -dict {PACKAGE_PIN W4 IOSTANDARD LVCMOS33} [get_ports {dip[4]}]   ;# DIP_SW5
set_property -dict {PACKAGE_PIN W1 IOSTANDARD LVCMOS33} [get_ports {dip[5]}]   ;# DIP_SW6
set_property -dict {PACKAGE_PIN V4 IOSTANDARD LVCMOS33} [get_ports {dip[6]}]   ;# DIP_SW7
set_property -dict {PACKAGE_PIN U4 IOSTANDARD LVCMOS33} [get_ports {dip[7]}]   ;# DIP_SW8
set_property -dict {PACKAGE_PIN L4 IOSTANDARD LVCMOS33} [get_ports {led[0]}]   ;# LED_D1
set_property -dict {PACKAGE_PIN M4 IOSTANDARD LVCMOS33} [get_ports {led[1]}]   ;# LED_D2
set_property -dict {PACKAGE_PIN M2 IOSTANDARD LVCMOS33} [get_ports {led[2]}]   ;# LED_D3
set_property -dict {PACKAGE_PIN N7 IOSTANDARD LVCMOS33} [get_ports {led[3]}]   ;# LED_D4
set_property -dict {PACKAGE_PIN M7 IOSTANDARD LVCMOS33} [get_ports {led[4]}]   ;# LED_D5
set_property -dict {PACKAGE_PIN M3 IOSTANDARD LVCMOS33} [get_ports {led[5]}]   ;# LED_D6
set_property -dict {PACKAGE_PIN M1 IOSTANDARD LVCMOS33} [get_ports {led[6]}]   ;# LED_D7
set_property -dict {PACKAGE_PIN N5 IOSTANDARD LVCMOS33} [get_ports {led[7]}]   ;# LED_D8
set_property -dict {PACKAGE_PIN F1 IOSTANDARD LVCMOS33} [get_ports {ar_seg[7]}]   ;# AR_SEG_A
set_property -dict {PACKAGE_PIN F5 IOSTANDARD LVCMOS33} [get_ports {ar_seg[6]}]   ;# AR_SEG_B
set_property -dict {PACKAGE_PIN E2 IOSTANDARD LVCMOS33} [get_ports {ar_seg[5]}]   ;# AR_SEG_C
set_property -dict {PACKAGE_PIN E4 IOSTANDARD LVCMOS33} [get_ports {ar_seg[4]}]   ;# AR_SEG_D
set_property -dict {PACKAGE_PIN J1 IOSTANDARD LVCMOS33} [get_ports {ar_seg[3]}]   ;# AR_SEG_E
set_property -dict {PACKAGE_PIN J3 IOSTANDARD LVCMOS33} [get_ports {ar_seg[2]}]   ;# AR_SEG_F
set_property -dict {PACKAGE_PIN J7 IOSTANDARD LVCMOS33} [get_ports {ar_seg[1]}]   ;# AR_SEG_G
set_property -dict {PACKAGE_PIN H2 IOSTANDARD LVCMOS33} [get_ports {ar_seg[0]}]   ;# AR_SEG_DP
set_property -dict {PACKAGE_PIN H4 IOSTANDARD LVCMOS33} [get_ports {ar_com[0]}]   ;# AR_SEG_S0
set_property -dict {PACKAGE_PIN H6 IOSTANDARD LVCMOS33} [get_ports {ar_com[1]}]   ;# AR_SEG_S1
set_property -dict {PACKAGE_PIN G1 IOSTANDARD LVCMOS33} [get_ports {ar_com[2]}]   ;# AR_SEG_S2
set_property -dict {PACKAGE_PIN G3 IOSTANDARD LVCMOS33} [get_ports {ar_com[3]}]   ;# AR_SEG_S3
set_property -dict {PACKAGE_PIN L6 IOSTANDARD LVCMOS33} [get_ports {ar_com[4]}]   ;# AR_SEG_S4
set_property -dict {PACKAGE_PIN K1 IOSTANDARD LVCMOS33} [get_ports {ar_com[5]}]   ;# AR_SEG_S5
set_property -dict {PACKAGE_PIN K3 IOSTANDARD LVCMOS33} [get_ports {ar_com[6]}]   ;# AR_SEG_S6
set_property -dict {PACKAGE_PIN K5 IOSTANDARD LVCMOS33} [get_ports {ar_com[7]}]   ;# AR_SEG_S7
set_property -dict {PACKAGE_PIN P1 IOSTANDARD LVCMOS33} [get_ports {seg[7]}]   ;# SEG_A
set_property -dict {PACKAGE_PIN P3 IOSTANDARD LVCMOS33} [get_ports {seg[6]}]   ;# SEG_B
set_property -dict {PACKAGE_PIN P7 IOSTANDARD LVCMOS33} [get_ports {seg[5]}]   ;# SEG_C
set_property -dict {PACKAGE_PIN N3 IOSTANDARD LVCMOS33} [get_ports {seg[4]}]   ;# SEG_D
set_property -dict {PACKAGE_PIN T5 IOSTANDARD LVCMOS33} [get_ports {seg[3]}]   ;# SEG_E
set_property -dict {PACKAGE_PIN R2 IOSTANDARD LVCMOS33} [get_ports {seg[2]}]   ;# SEG_F
set_property -dict {PACKAGE_PIN R4 IOSTANDARD LVCMOS33} [get_ports {seg[1]}]   ;# SEG_G
set_property -dict {PACKAGE_PIN R6 IOSTANDARD LVCMOS33} [get_ports {seg[0]}]   ;# SEG_DP
set_property -dict {PACKAGE_PIN T2 IOSTANDARD LVCMOS33} [get_ports {f_r[0]}]   ;# F_LED1_RED
set_property -dict {PACKAGE_PIN U1 IOSTANDARD LVCMOS33} [get_ports {f_r[1]}]   ;# F_LED2_RED
set_property -dict {PACKAGE_PIN P2 IOSTANDARD LVCMOS33} [get_ports {f_r[2]}]   ;# F_LED3_RED
set_property -dict {PACKAGE_PIN R3 IOSTANDARD LVCMOS33} [get_ports {f_r[3]}]   ;# F_LED4_RED
set_property -dict {PACKAGE_PIN U5 IOSTANDARD LVCMOS33} [get_ports {f_g[0]}]   ;# F_LED1_GREEN
set_property -dict {PACKAGE_PIN V1 IOSTANDARD LVCMOS33} [get_ports {f_g[1]}]   ;# F_LED2_GREEN
set_property -dict {PACKAGE_PIN R7 IOSTANDARD LVCMOS33} [get_ports {f_g[2]}]   ;# F_LED3_GREEN
set_property -dict {PACKAGE_PIN T6 IOSTANDARD LVCMOS33} [get_ports {f_g[3]}]   ;# F_LED4_GREEN
set_property -dict {PACKAGE_PIN U3 IOSTANDARD LVCMOS33} [get_ports {f_b[0]}]   ;# F_LED1_BLUE
set_property -dict {PACKAGE_PIN W2 IOSTANDARD LVCMOS33} [get_ports {f_b[1]}]   ;# F_LED2_BLUE
set_property -dict {PACKAGE_PIN R5 IOSTANDARD LVCMOS33} [get_ports {f_b[2]}]   ;# F_LED3_BLUE
set_property -dict {PACKAGE_PIN T3 IOSTANDARD LVCMOS33} [get_ports {f_b[3]}]   ;# F_LED4_BLUE
set_property -dict {PACKAGE_PIN A4 IOSTANDARD LVCMOS33} [get_ports {lcd_d[0]}]   ;# TLCD_D0
set_property -dict {PACKAGE_PIN B2 IOSTANDARD LVCMOS33} [get_ports {lcd_d[1]}]   ;# TLCD_D1
set_property -dict {PACKAGE_PIN C3 IOSTANDARD LVCMOS33} [get_ports {lcd_d[2]}]   ;# TLCD_D2
set_property -dict {PACKAGE_PIN D4 IOSTANDARD LVCMOS33} [get_ports {lcd_d[3]}]   ;# TLCD_D3
set_property -dict {PACKAGE_PIN A2 IOSTANDARD LVCMOS33} [get_ports {lcd_d[4]}]   ;# TLCD_D4
set_property -dict {PACKAGE_PIN C5 IOSTANDARD LVCMOS33} [get_ports {lcd_d[5]}]   ;# TLCD_D5
set_property -dict {PACKAGE_PIN C1 IOSTANDARD LVCMOS33} [get_ports {lcd_d[6]}]   ;# TLCD_D6
set_property -dict {PACKAGE_PIN D1 IOSTANDARD LVCMOS33} [get_ports {lcd_d[7]}]   ;# TLCD_D7
set_property -dict {PACKAGE_PIN A6 IOSTANDARD LVCMOS33} [get_ports {lcd_e}]   ;# TLCD_E
set_property -dict {PACKAGE_PIN G6 IOSTANDARD LVCMOS33} [get_ports {lcd_rs}]   ;# TLCD_RS
set_property -dict {PACKAGE_PIN D6 IOSTANDARD LVCMOS33} [get_ports {lcd_rw}]   ;# TLCD_RW
set_property -dict {PACKAGE_PIN AA22 IOSTANDARD LVCMOS33} [get_ports {servo}]   ;# SERVO_CTRL
set_property -dict {PACKAGE_PIN Y21 IOSTANDARD LVCMOS33} [get_ports {piezo}]   ;# PIEZO
set_property -dict {PACKAGE_PIN Y20 IOSTANDARD LVCMOS33} [get_ports {step[3]}]   ;# STEP_A
set_property -dict {PACKAGE_PIN Y22 IOSTANDARD LVCMOS33} [get_ports {step[2]}]   ;# STEP_B
set_property -dict {PACKAGE_PIN AA20 IOSTANDARD LVCMOS33} [get_ports {step[1]}]   ;# STEP_AN
set_property -dict {PACKAGE_PIN AA21 IOSTANDARD LVCMOS33} [get_ports {step[0]}]   ;# STEP_BN
set_property -dict {PACKAGE_PIN E3 IOSTANDARD LVCMOS33} [get_ports {dac_d[0]}]   ;# DAC_D0
set_property -dict {PACKAGE_PIN E5 IOSTANDARD LVCMOS33} [get_ports {dac_d[1]}]   ;# DAC_D1
set_property -dict {PACKAGE_PIN D2 IOSTANDARD LVCMOS33} [get_ports {dac_d[2]}]   ;# DAC_D2
set_property -dict {PACKAGE_PIN D5 IOSTANDARD LVCMOS33} [get_ports {dac_d[3]}]   ;# DAC_D3
set_property -dict {PACKAGE_PIN C2 IOSTANDARD LVCMOS33} [get_ports {dac_d[4]}]   ;# DAC_D4
set_property -dict {PACKAGE_PIN C4 IOSTANDARD LVCMOS33} [get_ports {dac_d[5]}]   ;# DAC_D5
set_property -dict {PACKAGE_PIN B1 IOSTANDARD LVCMOS33} [get_ports {dac_d[6]}]   ;# DAC_D6
set_property -dict {PACKAGE_PIN B3 IOSTANDARD LVCMOS33} [get_ports {dac_d[7]}]   ;# DAC_D7
set_property -dict {PACKAGE_PIN G2 IOSTANDARD LVCMOS33} [get_ports {dac_ab}]   ;# DAC_A_B
set_property -dict {PACKAGE_PIN E1 IOSTANDARD LVCMOS33} [get_ports {dac_csn}]   ;# DAC_CSN
set_property -dict {PACKAGE_PIN F4 IOSTANDARD LVCMOS33} [get_ports {dac_ldacn}]   ;# DAC_LDACN
set_property -dict {PACKAGE_PIN G4 IOSTANDARD LVCMOS33} [get_ports {dac_wrn}]   ;# DAC_WRN
set_property -dict {PACKAGE_PIN H3 IOSTANDARD LVCMOS33} [get_ports {spi_cs}]   ;# SPI_AD (chip select로 가정)
set_property -dict {PACKAGE_PIN H5 IOSTANDARD LVCMOS33} [get_ports {spi_din}]   ;# SPI_DIN (입력으로만 사용)
set_property -dict {PACKAGE_PIN J6 IOSTANDARD LVCMOS33} [get_ports {spi_dout}]   ;# SPI_DOUT
set_property -dict {PACKAGE_PIN H7 IOSTANDARD LVCMOS33} [get_ports {spi_sck}]   ;# SPI_SCK

## 키·DIP 등 느린 입력은 동기화하므로 타이밍 분석에서 뺀다
set_false_path -from [get_ports {key[*] dip[*] spi_din spi_dout}]
## 행렬 키패드 모드(KEY_MODE = 1)에서는 행 핀(key[5]~key[8])을 1 ms마다 구동한다. 느린 출력이라 타이밍에서 뺀다
set_false_path -to [get_ports {key[*]}]
set_property CFGBVS VCCO [current_design]
set_property CONFIG_VOLTAGE 3.3 [current_design]
