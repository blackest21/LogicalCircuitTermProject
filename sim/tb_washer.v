`timescale 1ms/1us
// 전체 시나리오 시험: washer_top 을 CLK_HZ = 1000 (1클럭 = 1 ms)으로 돌리고 DIP5(데모 배속)를 켠다.
// 상태가 바뀔 때마다 LCD 두 줄을 찍고, 상태 순서를 기대값과 비교한다.
module tb_washer;

`include "washer_defs.vh"

reg clk = 0;
always #0.5 clk = ~clk;

reg [11:0] key = 0;
reg [7:0]  dip = 8'b0001_0000;       // DIP5 배속 ON, DIP8 OFF(리셋)
wire [7:0] led, ar_seg, ar_com, seg, dac_d, lcd_d;
wire [3:0] f_r, f_g, f_b, step;
wire lcd_e, lcd_rs, lcd_rw, servo, piezo, dac_csn, dac_wrn, dac_ldacn, dac_ab, spi_cs, spi_sck;

wire [11:0] key_w = key;           // key 포트가 inout이라 wire로 연결
washer_top #(.CLK_HZ(1000)) dut(clk, key_w, dip, led, ar_seg, ar_com, seg, f_r, f_g, f_b,
  lcd_e, lcd_rs, lcd_rw, lcd_d, servo, step, piezo,
  dac_d, dac_csn, dac_wrn, dac_ldacn, dac_ab, spi_cs, spi_sck, 1'b0, 1'b1);   // SPI_DOUT = 1: ADC 255(밝음) -> 깨끗

wire [4:0] st = dut.u_ctrl.state;
wire [127:0] L1 = dut.line1, L2 = dut.line2;

integer err = 0, i, k, tlen = 0, zero_err = 0, nchk = 0;
reg [4:0] trace [0:63];
reg [4:0] prev = 5'd31;
reg saw_warn_fill, saw_warn_drain, saw_warn_ue, saw_done_mel, saw_step;
reg [6:0] rm0; reg [5:0] rs0; reg [4:0] gm0; reg [5:0] gs0;

function [8*6-1:0] sname;
 input [4:0] s;
 case (s)
  S_IDLE: sname = "IDLE  "; S_DELAY: sname = "DELAY "; S_LOCK: sname = "LOCK  "; S_FILL: sname = "FILL  ";
  S_HEAT: sname = "HEAT  "; S_WASH: sname = "WASH  "; S_DRAIN: sname = "DRAIN "; S_RFILL: sname = "RFILL ";
  S_RINSE: sname = "RINSE "; S_CHECK: sname = "CHECK "; S_RDRAIN: sname = "RDRAIN"; S_LOOSE: sname = "LOOSE ";
  S_SPIN: sname = "SPIN  "; S_BAL: sname = "BAL   "; S_STOP: sname = "STOP  "; S_UNLOCK: sname = "UNLOCK";
  S_DONE: sname = "DONE  "; S_PAUSE: sname = "PAUSE "; S_ERR: sname = "ERR   "; S_CANCEL: sname = "CANCEL";
  default: sname = "??????";
 endcase
endfunction

// 상태 변화 기록 + LCD 출력 (한 클럭 늦게 찍어 레지스터가 바뀐 뒤 값을 보인다)
reg changed = 0;
reg [4:0] pst;
always @(posedge clk) begin
 changed <= (st != prev);
 pst <= st;
 if (st != prev) begin
  if (tlen < 64) trace[tlen] = st;
  tlen = tlen + 1;
  prev = st;
 end
 if (changed) $display("%8.0f ms  %s  |%s|  |%s|", $realtime, sname(pst), L1, L2);
end

// 문자열 길이 점검: LCD 버퍼에 0x00이 있으면 16글자가 안 된 줄
always @(posedge clk) if (dip[7]) begin
 for (k = 0; k < 16; k = k + 1) begin
  if (L1[8*k +: 8] == 8'h00 || L2[8*k +: 8] == 8'h00) begin
   if (zero_err < 5) $display("  FAIL 0x00 in LCD line at state %s: |%s| |%s|", sname(st), L1, L2);
   zero_err = zero_err + 1;
  end
 end
end

always @(posedge clk) begin
 if (dut.u_ctrl.warn_code == W_FILL)  saw_warn_fill = 1;
 if (dut.u_ctrl.warn_code == W_DRAIN) saw_warn_drain = 1;
 if (dut.u_ctrl.warn_code == W_UE)    saw_warn_ue = 1;
 if (dut.u_buz.pri == 3'd5)           saw_done_mel = 1;
 if (st == S_WASH && step != 0)       saw_step = 1;
end

// HD44780 모델 (DDRAM)
reg [7:0] ddram [0:127];
reg [6:0] ac = 0;
always @(negedge lcd_e) if (dip[7]) begin
 if (!lcd_rs) begin if (lcd_d[7]) ac = lcd_d[6:0]; end
 else begin ddram[ac] = lcd_d; ac = ac + 1; end
end

// DAC 모델: WRN 상승 엣지에 래치
reg [7:0] dac_a, dac_b;
always @(posedge dac_wrn) if (!dac_csn) begin if (dac_ab) dac_b = dac_d; else dac_a = dac_d; end

task check;
 input cond;
 input [8*56-1:0] msg;
 begin
  nchk = nchk + 1;
  if (cond) $display("  ok   %0s", msg);
  else begin $display("  FAIL %0s", msg); err = err + 1; end
 end
endtask

task clk_n; input integer n; begin repeat (n) @(posedge clk); end endtask

// 기록값 a(분:초)와 지금 값 b가 0~3초 차이 안인지 (키를 누르는 동안 시간이 조금 흐른다)
function close;
 input [6:0] am; input [5:0] as; input [6:0] bm; input [5:0] bs;
 integer d;
 begin d = (am * 60 + as) - (bm * 60 + bs); close = (d >= 0 && d <= 3); end
endfunction

// 헹굼 추가 순간 전체 남은 시간이 몇 분 늘었는지
integer add_n = 0, add_bad = 0;
reg add_d = 0; reg [6:0] add_rm;
always @(posedge clk) begin
 add_d <= dut.u_ctrl.chk_end && dut.u_ctrl.add_rinse;
 if (dut.u_ctrl.chk_end && dut.u_ctrl.add_rinse) add_rm <= dut.u_ctrl.rem_min;
 if (add_d) begin add_n = add_n + 1; if (dut.u_ctrl.rem_min != add_rm + 7) add_bad = add_bad + 1; end
end

task press;              // 키 번호 1~12 (10 = *, 11 = 0, 12 = #)
 input integer n;
 begin key[n-1] = 1; clk_n(20); key[n-1] = 0; clk_n(20); end
endtask

task wait_st;
 input [4:0] s;
 input integer maxc;
 integer c;
 begin
  c = 0;
  while (st != s && c < maxc) begin @(posedge clk); c = c + 1; end
  if (st != s) begin $display("  FAIL timeout waiting %s (now %s)", sname(s), sname(st)); err = err + 1; end
  clk_n(2);
 end
endtask

task power_on;           // DIP8 OFF -> ON, 나머지 DIP는 d
 input [6:0] d;
 begin
  dip = {1'b0, d}; clk_n(5);
  dip = {1'b1, d}; clk_n(30);
  tlen = 0; prev = st;
  saw_warn_fill = 0; saw_warn_drain = 0; saw_warn_ue = 0; saw_done_mel = 0; saw_step = 0;
 end
endtask

// 기록된 순서와 기대 순서 비교
reg [5*32-1:0] exp;
task expect_trace;
 input integer n;
 input [8*40-1:0] msg;
 integer j, bad;
 begin
  bad = (tlen != n);
  for (j = 0; j < n && j < tlen; j = j + 1) if (trace[j] !== exp[5*(n-1-j) +: 5]) bad = 1;
  if (bad) begin
   $write("        got:");
   for (j = 0; j < tlen && j < 64; j = j + 1) $write(" %0s", sname(trace[j]));
   $write("\n");
  end
  check(!bad, msg);
 end
endtask

task lcd_matches;
 input [8*40-1:0] msg;
 reg [127:0] r0, r1;
 begin
  clk_n(400);
  for (i = 0; i < 16; i = i + 1) begin r0[127 - 8*i -: 8] = ddram[i]; r1[127 - 8*i -: 8] = ddram[64 + i]; end
  $display("        LCD panel |%s| |%s|", r0, r1);
  check(r0 == L1 && r1 == L2, msg);
 end
endtask

always begin
 clk_n(10);

 // ---------------------------------------------------------------- S1
 $display("\n=== S1 표준 코스 정상 동작");
 power_on(7'b001_0000);
 press(1);
 check(dut.u_ctrl.course == 0 && dut.u_ctrl.water_sel == 7 && dut.u_ctrl.rinse_set == 2 && dut.u_ctrl.spin_lv == 3 && dut.u_ctrl.temp_sel == 2,
       "standard defaults: water 70%, rinse 2, spin strong, 40C");
 check(L1 == "READY  STANDARD " && L2 == "W 70% R2 S3  40C", "IDLE LCD text");
 tlen = 0;
 press(12);
 check(dut.u_ctrl.rem_min == 42, "estimated total 42 min");
 wait_st(S_WASH, 20000);
 check(dut.u_ctrl.stg_min == 12 && dut.u_ctrl.stg_sec == 0 && dut.u_ctrl.lock == 1, "WASH stage 12:00, door locked");
 check(dut.u_plant.temp >= 40 && dut.u_plant.lvl >= 179, "water 179 (70%), heated to 40C");
 check(led[1] && led[2], "LED2 fill, LED3 heat lit as past steps (40C)");
 clk_n(100);
 check(dac_a == 8'd49 && dac_b == 8'd49, "DAC A/B: water 70% -> 7 bars (code 49)");
 wait_st(S_DONE, 200000);
 exp = {S_LOCK, S_FILL, S_HEAT, S_WASH, S_DRAIN, S_RFILL, S_RINSE, S_CHECK, S_RDRAIN,
        S_RFILL, S_RINSE, S_CHECK, S_RDRAIN, S_LOOSE, S_SPIN, S_STOP, S_UNLOCK, S_DONE};
 expect_trace(18, "S1 state order");
 check(saw_step && saw_done_mel, "drum stepped in WASH, done melody started");
 check(dut.u_ctrl.lock == 0 && L1 == "FINISHED!       ", "DONE: unlocked, FINISHED!");
 lcd_matches("LCD panel shows DONE buffer");
 press(5);
 check(st == S_IDLE, "any key -> IDLE");

 // ---------------------------------------------------------------- S2
 $display("\n=== S2 문 열린 채 시작");
 power_on(7'b001_0001);
 press(12); clk_n(5);
 check(st == S_IDLE && dut.u_ctrl.note_code == N_DOOR && L2 == "!CLOSE THE DOOR ", "stays IDLE, !CLOSE THE DOOR");
 clk_n(2100);
 check(L2 == "W 70% R2 S3  40C", "note disappears after 2 s");

 // ---------------------------------------------------------------- S3
 $display("\n=== S3 헹굼 급수 중 급수 차단 E1 -> 원인 해결 -> 이어서");
 power_on(7'b001_0000);
 press(2); tlen = 0; press(12);
 wait_st(S_WASH, 20000);
 check(led[1] && !led[2], "cold course: LED3 heat stays off");
 dip[1] = 1;
 wait_st(S_ERR, 100000);
 check(dut.u_ctrl.err_code == E_E1 && dut.u_ctrl.resume_state == S_RFILL, "ERR E1 in RFILL");
 check(saw_warn_fill, "!WATER SLOW warning came before E1");
 check(L1 == "E1 NO WATER IN  " && dut.u_drum.dir == 0, "LCD E1, drum stopped");
 rm0 = dut.u_ctrl.rem_min; rs0 = dut.u_ctrl.rem_sec;
 press(12); clk_n(5);
 check(st == S_ERR && L2 == "!FIX CAUSE FIRST", "# with cause -> rejected");
 check(dut.u_buz.pri == 3'd7 && dut.u_buz.idx == 5'd4, "reject tone plays over alarm");
 clk_n(200);
 check(dut.u_buz.pri == 3'd6, "alarm resumes after reject tone");
 dip[1] = 0; clk_n(20);
 press(12);
 check(st == S_RFILL && close(rm0, rs0, dut.u_ctrl.rem_min, dut.u_ctrl.rem_sec), "resume RFILL, total time continues");
 check(dut.u_buz.pri == 3'd1, "key tone on resume from ERR");
 wait_st(S_DONE, 200000);
 exp = {S_LOCK, S_FILL, S_WASH, S_DRAIN, S_RFILL, S_ERR, S_RFILL, S_RINSE, S_CHECK, S_RDRAIN,
        S_LOOSE, S_SPIN, S_STOP, S_UNLOCK, S_DONE};
 expect_trace(15, "S3 state order (quick course, cold)");

 // ---------------------------------------------------------------- S3b
 $display("\n=== S3b E1 상태에서 취소");
 power_on(7'b001_0010);
 tlen = 0; press(12);
 wait_st(S_ERR, 100000);
 press(11);
 check(dut.u_buz.pri == 3'd1, "key tone on cancel from ERR");
 wait_st(S_IDLE, 20000);
 exp = {S_LOCK, S_FILL, S_ERR, S_CANCEL, S_STOP, S_UNLOCK, S_IDLE};
 expect_trace(7, "S3b FILL->E1->cancel->IDLE");
 dip[1] = 0;

 // ---------------------------------------------------------------- S4
 $display("\n=== S4 마지막 헹굼이 탁함(DIP6) -> 헹굼 추가 최대 2회");
 power_on(7'b011_0000);
 press(2); tlen = 0; press(12);
 add_n = 0; add_bad = 0;
 wait_st(S_CHECK, 100000);
 wait_st(S_RDRAIN, 5000);
 check(dut.u_ctrl.rinse_tot == 2 && add_n == 1 && add_bad == 0, "rinse +1, total +7 min (quick: 3+4)");
 check(L2 == "!RINSE +1 ADDED ", "LCD !RINSE +1 ADDED");
 wait_st(S_DONE, 200000);
 check(add_n == 2 && add_bad == 0, "exactly 2 extra rinses, each +7 min");
 exp = {S_LOCK, S_FILL, S_WASH, S_DRAIN, S_RFILL, S_RINSE, S_CHECK, S_RDRAIN,
        S_RFILL, S_RINSE, S_CHECK, S_RDRAIN, S_RFILL, S_RINSE, S_CHECK, S_RDRAIN,
        S_LOOSE, S_SPIN, S_STOP, S_UNLOCK, S_DONE};
 expect_trace(21, "S4 1 + 2 extra rinses");

 // ---------------------------------------------------------------- S5
 $display("\n=== S5 탈수 가속 중 쏠림(DIP4) -> 재배치 3회 -> 약한 탈수 UE");
 power_on(7'b001_1000);
 press(2); tlen = 0; press(12);
 wait_st(S_STOP, 200000);
 check(dut.u_ctrl.bal_try == 3 && dut.u_ctrl.spin_weak == 1 && saw_warn_ue, "3 tries, weak spin, !UNBALANCED UE");
 wait_st(S_DONE, 20000);
 exp = {S_LOCK, S_FILL, S_WASH, S_DRAIN, S_RFILL, S_RINSE, S_CHECK, S_RDRAIN, S_LOOSE,
        S_SPIN, S_BAL, S_SPIN, S_BAL, S_SPIN, S_BAL, S_SPIN, S_STOP, S_UNLOCK, S_DONE};
 expect_trace(19, "S5 state order");

 // ---------------------------------------------------------------- S6a
 $display("\n=== S6a 물 있을 때 일시정지 -> 잠금 유지 -> 재개 -> 취소");
 power_on(7'b001_0000);
 press(1); press(12);
 wait_st(S_WASH, 20000); clk_n(300);
 press(10);
 check(st == S_PAUSE && dut.u_ctrl.lock == 1 && L2 == "!WATER IN DRUM  ", "PAUSE keeps lock, !WATER IN DRUM");
 gm0 = dut.u_ctrl.stg_min; gs0 = dut.u_ctrl.stg_sec;
 clk_n(3000);
 check(L1 == "PAUSED    WASH  " && dut.u_ctrl.stg_min == gm0 && dut.u_ctrl.stg_sec == gs0, "stage time frozen");
 tlen = 0;
 press(10);
 check(st == S_WASH && close(gm0, gs0, dut.u_ctrl.stg_min, dut.u_ctrl.stg_sec), "resume WASH, same stage time");
 press(11);
 wait_st(S_IDLE, 20000);
 exp = {S_WASH, S_CANCEL, S_STOP, S_UNLOCK, S_IDLE};
 expect_trace(5, "S6a cancel drains then IDLE");
 check(dut.u_plant.lvl == 0, "water drained");

 // ---------------------------------------------------------------- S6b
 $display("\n=== S6b 물 없을 때 일시정지 -> 잠금 해제 -> 문 열고 닫고 -> 재잠금 후 재개");
 power_on(7'b001_0000);
 press(2); press(12);
 wait_st(S_SPIN, 100000); clk_n(500);
 tlen = 0;
 press(10);
 gm0 = dut.u_ctrl.stg_min; gs0 = dut.u_ctrl.stg_sec;
 check(st == S_PAUSE && dut.u_ctrl.lock == 0, "PAUSE with no water -> unlocked");
 dip[0] = 1; clk_n(50);
 check(st == S_PAUSE, "door open in PAUSE is allowed");
 press(10);
 check(st == S_PAUSE && L2 == "!CLOSE THE DOOR ", "resume with door open -> rejected");
 dip[0] = 0; clk_n(20);
 press(10);
 wait_st(S_SPIN, 2000);
 check(close(gm0, gs0, dut.u_ctrl.stg_min, dut.u_ctrl.stg_sec), "SPIN resumes with same stage time");
 wait_st(S_DONE, 100000);
 exp = {S_PAUSE, S_LOCK, S_SPIN, S_STOP, S_UNLOCK, S_DONE};
 expect_trace(6, "S6b PAUSE->LOCK->SPIN");

 // ---------------------------------------------------------------- S7
 $display("\n=== S7 어린이 잠금(DIP7)");
 power_on(7'b001_0000);
 press(1); press(12);
 wait_st(S_WASH, 20000);
 dip[6] = 1; clk_n(20);
 press(1); clk_n(2);
 check(st == S_WASH && L2 == "!CHILD LOCK ON  ", "key ignored, !CHILD LOCK ON");
 press(10);
 check(st == S_WASH, "pause key ignored too");
 dip[6] = 0; clk_n(20);
 press(11);
 wait_st(S_IDLE, 20000);

 // ---------------------------------------------------------------- S8
 $display("\n=== S8 예약 2시간 -> 카운트다운 -> 자동 시작");
 power_on(7'b001_0000);
 press(2); press(9); press(9);
 check(L1 == "RSV02H QUICK    ", "IDLE shows reservation 2 h");
 tlen = 0; press(12);
 check(st == S_DELAY, "DELAY");
 clk_n(500);
 check(L1 == "DELAY      01:59", "DELAY 01:59 countdown");
 wait_st(S_LOCK, 130000);
 wait_st(S_FILL, 2000);
 press(11);
 wait_st(S_IDLE, 20000);
 exp = {S_DELAY, S_LOCK, S_FILL, S_CANCEL, S_STOP, S_UNLOCK, S_IDLE};
 expect_trace(7, "S8 DELAY->LOCK->FILL");

 // ---------------------------------------------------------------- S9
 $display("\n=== S9 세탁 중 문 열림(DIP1) -> dE -> 문 닫고 # -> 재잠금 -> 세탁 이어서");
 power_on(7'b001_0000);
 press(1); press(12);
 wait_st(S_WASH, 20000); clk_n(2000);
 tlen = 0;
 dip[0] = 1; clk_n(15);
 gm0 = dut.u_ctrl.stg_min; gs0 = dut.u_ctrl.stg_sec;
 check(st == S_ERR && dut.u_ctrl.err_code == E_DE && step == 0 && dut.u_ctrl.lock == 1, "ERR dE, drum stopped");
 check(L1 == "dE DOOR OPENED  ", "LCD dE DOOR OPENED");
 press(12);
 check(st == S_ERR, "# with door open -> rejected");
 dip[0] = 0; clk_n(20);
 press(12);
 wait_st(S_WASH, 2000);
 check(close(gm0, gs0, dut.u_ctrl.stg_min, dut.u_ctrl.stg_sec), "WASH continues with same stage time");
 exp = {S_ERR, S_LOCK, S_WASH};
 expect_trace(3, "S9 ERR->LOCK->WASH");
 press(11);
 wait_st(S_IDLE, 20000);

 // ---------------------------------------------------------------- S10
 $display("\n=== S10 탈수만 코스");
 power_on(7'b001_0000);
 press(4);
 check(L1 == "READY  SPIN ONLY" && L2 == "W --% R0 S3  CLD", "IDLE SPIN ONLY, no water");
 press(5); clk_n(2);
 check(L2 == "!KEY NOT ALLOWED", "water key rejected in spin-only");
 clk_n(2100); press(8); clk_n(2);
 check(L2 == "!KEY NOT ALLOWED" && dut.u_ctrl.spin_lv == 2'd3, "spin key rejected in spin-only");
 tlen = 0; press(12);
 check(dut.u_ctrl.rem_min == 8, "estimate 8 min");
 wait_st(S_SPIN, 100000);
 check(led[4:1] == 4'b0000 && led[5], "spin-only: only LED6 drain lit as past step");
 wait_st(S_DONE, 100000);
 exp = {S_LOCK, S_DRAIN, S_LOOSE, S_SPIN, S_STOP, S_UNLOCK, S_DONE};
 expect_trace(7, "S10 state order");

 // ---------------------------------------------------------------- S11
 $display("\n=== S11 배수 막힘(DIP3) -> 느림 경고 -> E2 -> 해결 -> 배수 이어서");
 power_on(7'b001_0000);
 press(2); press(12);
 wait_st(S_WASH, 20000);
 dip[2] = 1;
 wait_st(S_ERR, 100000);
 check(dut.u_ctrl.err_code == E_E2 && dut.u_ctrl.resume_state == S_DRAIN && saw_warn_drain, "!DRAIN SLOW then E2 in DRAIN");
 dip[2] = 0; clk_n(20);
 tlen = 0; press(12);
 wait_st(S_RFILL, 20000);
 exp = {S_DRAIN, S_RFILL};
 expect_trace(2, "S11 resume DRAIN -> RFILL");
 press(11);
 wait_st(S_IDLE, 20000);

 // ---------------------------------------------------------------- S12
 $display("\n=== S12 예약 대기 중 취소");
 power_on(7'b001_0000);
 press(9); tlen = 0; press(12);
 clk_n(100); press(11);
 exp = {S_DELAY, S_IDLE};
 expect_trace(2, "S12 DELAY -> IDLE");


 // ---------------------------------------------------------------- S13
 $display("\n=== S13 표준 + 옵션 변경(물 100%, 60C, 헹굼 4) -> 예상 시간, 가열 시간, 100% 표시");
 power_on(7'b001_0000);
 press(2);
 check(dut.u_ctrl.water_sel == 5 && dut.u_ctrl.tgt == 128 && L2 == "W 50% R1 S2  CLD", "quick default water 50% (128)");
 press(5);
 check(dut.u_ctrl.water_sel == 6 && dut.u_ctrl.tgt == 153, "water key: 50 -> 60% (153)");
 press(5); press(5); press(5); press(5); press(5);
 check(dut.u_ctrl.water_sel == 1 && dut.u_ctrl.tgt == 26 && L2 == "W 10% R1 S2  CLD", "water key wraps 100 -> 10% (26)");
 press(1); press(5); press(5); press(5); press(6); press(7); press(7);
 check(L2 == "W100% R4 S3  60C" && dut.u_ctrl.tgt == 255, "options: water 100%, rinse 4, spin 3, 60C");
 press(12);
 check(dut.u_ctrl.rem_min == 65, "estimate 12+5+5x5+4x4+7 = 65 min");
 wait_st(S_HEAT, 20000);
 check(dut.u_ctrl.stg_min == 4 && dut.u_ctrl.stg_sec == 30, "HEAT 15->60C estimate 04:30");
 wait_st(S_WASH, 20000);
 check(dut.u_plant.temp >= 60 && dut.u_plant.lvl == 255, "water 255 (100%), 60C");
 clk_n(100);
 check(dac_a == 8'd69 && dut.u_sfmt.chars[39:30] == {5'd15, 5'd19}, "100%: 10 bars (code 69), 7-seg FU");
 press(11); wait_st(S_IDLE, 20000);

 // ---------------------------------------------------------------- S14
 $display("\n=== S14 처음 잠그는 중 문 열림 -> 대기로");
 power_on(7'b001_0000);
 tlen = 0; press(12);
 dip[0] = 1; clk_n(15);
 check(st == S_IDLE && L2 == "!CLOSE THE DOOR ", "LOCK -> IDLE, !CLOSE THE DOOR");
 exp = {S_LOCK, S_IDLE};
 expect_trace(2, "S14 LOCK -> IDLE");
 dip[0] = 0; clk_n(20);

 // ---------------------------------------------------------------- S15
 $display("\n=== S15 물 있는 일시정지 중 문 열림 -> dE -> 재잠금 후 멈췄던 세탁으로");
 power_on(7'b001_0000);
 press(1); press(12);
 wait_st(S_WASH, 20000); clk_n(500);
 press(10);
 gm0 = dut.u_ctrl.stg_min; gs0 = dut.u_ctrl.stg_sec;
 tlen = 0;
 dip[0] = 1; clk_n(15);
 check(st == S_ERR && dut.u_ctrl.err_code == E_DE && dut.u_ctrl.resume_state == S_WASH, "PAUSE + door -> dE, resume WASH");
 dip[0] = 0; clk_n(20);
 press(12);
 wait_st(S_WASH, 2000);
 check(close(gm0, gs0, dut.u_ctrl.stg_min, dut.u_ctrl.stg_sec), "WASH stage time continues");
 exp = {S_ERR, S_LOCK, S_WASH};
 expect_trace(3, "S15 ERR -> LOCK -> WASH");
 press(11); wait_st(S_IDLE, 20000);

 // ---------------------------------------------------------------- S16
 $display("\n=== S16 배수 막힌 채 취소 -> CANCEL에서 E2 -> 해결 -> 배수 후 대기");
 power_on(7'b001_0000);
 press(2); press(12);
 wait_st(S_WASH, 20000);
 dip[2] = 1; clk_n(20);
 tlen = 0; press(11);
 wait_st(S_ERR, 20000);
 check(dut.u_ctrl.err_code == E_E2 && dut.u_ctrl.resume_state == S_CANCEL, "E2 during CANCEL");
 dip[2] = 0; clk_n(20);
 press(12);
 wait_st(S_IDLE, 20000);
 exp = {S_CANCEL, S_ERR, S_CANCEL, S_STOP, S_UNLOCK, S_IDLE};
 expect_trace(6, "S16 cancel ends in IDLE, not DONE");

 // ---------------------------------------------------------------- S17
 $display("\n=== S17 울·섬세 코스 -> 섬세 드럼 패턴");
 power_on(7'b001_0000);
 press(3); press(12);
 wait_st(S_WASH, 20000);
 check(dut.u_ctrl.drum_mode == D_DELI && dut.u_plant.temp >= 30, "WASH uses delicate pattern, 30C");
 press(11); wait_st(S_IDLE, 20000);

 // ---------------------------------------------------------------- S18
 $display("\n=== S18 대기 중 '*' 거부, '0' 설정 초기화(예약도 지움)");
 power_on(7'b001_0000);
 press(2); press(9);
 press(10); clk_n(2);
 check(st == S_IDLE && L2 == "!KEY NOT ALLOWED", "'*' in IDLE rejected");
 press(11);
 check(dut.u_ctrl.course == 0 && dut.u_ctrl.delay_h == 0 && dut.u_ctrl.rinse_set == 2, "'0' -> standard defaults, no reservation");

 $display("\n0x00 in LCD buffer: %0d", zero_err);
 if (zero_err != 0) err = err + 1;
 if (err == 0) $display("WASHER PASS (%0d checks)", nchk);
 else $display("WASHER FAIL: %0d of %0d", err, nchk);
 $finish;
end

endmodule
