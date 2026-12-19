// 최상위: 핀 연결과 모듈 인스턴스만 둔다.
// 보드: COMBO II-DLD, Spartan-7 xc7s75fgga484-1, FPGA_CLK1(B6) = 1 MHz
// DIP8 = 전원(0이면 전체 리셋), DIP1 문 열림, DIP2 급수 차단, DIP3 배수 막힘, DIP4 쏠림,
// DIP5 데모 배속, DIP6 탁도 강제, DIP7 어린이 잠금
// (대기 중 DIP4 ON이면 7-segment가 ADC 점검 화면으로 바뀐다)
module washer_top(clk, key, dip, led, ar_seg, ar_com, seg, f_r, f_g, f_b,
  lcd_e, lcd_rs, lcd_rw, lcd_d, servo, step, piezo,
  dac_d, dac_csn, dac_wrn, dac_ldacn, dac_ab, spi_cs, spi_sck, spi_din, spi_dout);

`include "washer_defs.vh"

input clk;
inout [11:0] key;          // key[0] = KEY01 ... key[11] = KEY12, 누르면 1 (행렬 모드에서만 일부를 구동)
input [7:0] dip;           // dip[0] = DIP_SW1
output [7:0] led;
output [7:0] ar_seg, ar_com, seg;
output [3:0] f_r, f_g, f_b;
output lcd_e, lcd_rs, lcd_rw;
output [7:0] lcd_d;
output servo, piezo;
output [3:0] step;         // {STEP_A, STEP_B, STEP_AN, STEP_BN}
output [7:0] dac_d;
output dac_csn, dac_wrn, dac_ldacn, dac_ab;
output spi_cs, spi_sck;
input spi_din, spi_dout;

parameter CLK_HZ = 1000000;
parameter KEY_MODE = 0;    // 0 개별 핀, 1 행렬 스캔 (키 번호가 이상하면 보드에서 1로 바꿔 본다)

// 리셋: DIP8 OFF = 리셋. 켜질 때는 2단 동기화로 풀어 준다
reg [1:0] rs;                               // 리셋 동기화용
always @(posedge clk or negedge dip[7]) begin
 if (!dip[7]) rs <= 2'b11;                  // DIP8을 내리면 바로 리셋
 else rs <= {rs[0], 1'b0};                  // 올리면 클럭에 맞춰 두 클럭 뒤에 풀린다
end
wire rst = rs[1];

// 시간 틱
wire tick_1k, tick_1s, tick_m, blink, alt2s;
wire [7:0] dlv;            // 정리된 DIP 레벨
tick_gen #(.CLK_HZ(CLK_HZ)) u_tick(clk, rst, dlv[4], tick_1k, tick_1s, tick_m, blink, alt2s);  // dlv[4] = DIP5(빠른 시연)

// 입력 정리: 키 12개, DIP 7개 (DIP8은 리셋으로 직접 사용)
wire [11:0] klv, kp;                        // 키 12개의 정리된 값, 눌린 순간 펄스
wire [7:0]  dp_unused;
// 키 입력 앞단: KEY_MODE 0 = 키마다 핀 하나(기본), 1 = 4x3 행렬 스캔 (key_in.v 참고)
wire [11:0] kraw, k_oe, k_o;
key_in #(.KEY_MODE(KEY_MODE)) u_kin(clk, rst, tick_1k, key, kraw, k_oe, k_o);
genvar g;
generate
 for (g = 0; g < 12; g = g + 1) begin : g_kpin
  assign key[g] = (k_oe[g]) ? k_o[g] : 1'bz;  // 행렬 방식에서 고른 행만 구동하고 나머지는 Z
 end
endgenerate
generate
 for (g = 0; g < 12; g = g + 1) begin : g_key
  in_cond u_k(clk, rst, tick_1k, kraw[g], klv[g], kp[g]);  // 키 12개
 end
 for (g = 0; g < 7; g = g + 1) begin : g_dip
  in_cond u_d(clk, rst, tick_1k, dip[g], dlv[g], dp_unused[g]);  // DIP 1~7번
 end
endgenerate
assign dlv[7] = 1'b1;
assign dp_unused[7] = 1'b0;

wire [3:0] key_code;
wire key_hit;
key_enc u_kenc(kp, key_code, key_hit);      // 키 펄스를 번호로

// 주 제어기
wire [4:0] state, resume_state;
wire fill_en, drain_en, heat_en, lock, delicate, spin_weak, note_on, add_rinse;
wire [2:0] drum_mode, course, rinse_set, rinse_done, note_code, warn_code;
wire [3:0] rinse_tot, delay_h;
wire [7:0] tgt, lvl, turb;
wire [6:0] temp, rem_min;
wire [1:0] spin_lv, temp_sel, bal_try, err_code, dir;
wire [3:0] water_sel;
wire [5:0] delay_m, rem_sec, stg_sec;
wire [4:0] stg_min;
wire [2:0] spd;
wire ramping, turbid;
wire [15:0] raw16;
wire ev_key, ev_reject, ev_start, ev_done, ev_note;

washer_ctrl u_ctrl(clk, rst, tick_1k, tick_1s, tick_m, key_hit, key_code,
  dlv[0], dlv[1], dlv[2], dlv[3], dlv[6], turbid, lvl, temp, ramping,  // 문 열림, 급수 차단, 배수 막힘, 쏠림, 어린이 잠금
  state, resume_state, fill_en, drain_en, heat_en, drum_mode, lock,  // 상태와 장치 명령
  course, tgt, delicate, water_sel, rinse_set, rinse_tot, rinse_done, spin_lv, spin_weak, temp_sel,  // 코스와 설정 값
  delay_h, delay_m, rem_min, rem_sec, stg_min, stg_sec, bal_try, err_code,  // 예약, 남은 시간, 재배치, 오류
  note_code, note_on, warn_code, add_rinse,  // 안내, 경고, 헹굼 추가
  ev_key, ev_reject, ev_start, ev_done, ev_note);  // 버저로 보내는 신호

// 가상 세탁조
plant_model u_plant(clk, rst, tick_m, fill_en, drain_en, heat_en, tgt, dlv[1], dlv[2], lvl, temp);  // dlv[1] = DIP2, dlv[2] = DIP3

// 장치 드라이버
drum_drv #(.CLK_HZ(CLK_HZ)) u_drum(clk, rst, tick_1k, drum_mode, spin_lv, spin_weak, step, dir, spd, ramping);  // 스텝모터
lock_drv #(.CLK_HZ(CLK_HZ)) u_lock(clk, rst, lock, servo);  // 서보
buzzer   #(.CLK_HZ(CLK_HZ)) u_buz(clk, rst, tick_1k, ev_key, ev_reject, ev_start, ev_done, ev_note,
                                  (state == S_ERR), piezo);  // 오류 상태면 경보
dac_if u_dac(clk, rst, tick_1k, lvl, dac_d, dac_csn, dac_wrn, dac_ldacn, dac_ab);  // 수위 막대
adc_if u_adc(clk, rst, tick_1k, dlv[5], spi_cs, spi_sck, spi_din, spi_dout, turb, turbid, raw16);  // dlv[5] = DIP6(항상 탁함)

// 표시부
wire [127:0] line1, line2;
lcd_fmt u_lfmt(state, resume_state, course, tgt, rinse_tot, rinse_done, spin_lv, spin_weak, temp_sel,  // LCD 문구를 만든다
  delay_h, delay_m, rem_min, rem_sec, stg_min, stg_sec, bal_try, err_code,
  note_code, note_on, warn_code, alt2s, lvl, temp, turb, turbid, add_rinse, line1, line2);
lcd_drv #(.CLK_HZ(CLK_HZ)) u_ldrv(clk, rst, line1, line2, lcd_e, lcd_rs, lcd_rw, lcd_d);  // LCD에 쓴다

wire [39:0] chars;
wire [7:0] dps;
seg_fmt u_sfmt(state, dlv[3], lvl, temp, turb, raw16, dir, spd, rinse_tot, rinse_done, blink, chars, dps, seg);  // dlv[3] = DIP4
seg8_scan u_scan(clk, rst, tick_1k, chars, dps, ar_seg, ar_com);  // 8자리 7-segment

led_status u_led(state, resume_state, lock, (warn_code != W_NONE), (temp_sel == 2'd0), (course == C_SPIN), lvl, temp, turbid, blink, led, f_r, f_g, f_b);

endmodule
