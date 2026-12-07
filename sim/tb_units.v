`timescale 1us/1ns
// 모듈별 단위 시험: in_cond, bin2bcd, lock_drv, drum_drv, lcd_drv, adc_if
// 실행: sim/run.sh  (마지막 줄에 PASS/FAIL 개수)
module tb_units;

`include "washer_defs.vh"

reg clk = 0, rst = 1;
integer err = 0, i, n, hi, t0;

always #0.5 clk = ~clk;          // 1 MHz

// 1 ms 틱 (1000클럭마다)
reg [9:0] c1k = 0;
wire tick_1k = (c1k == 999);
always @(posedge clk) c1k <= tick_1k ? 0 : c1k + 1;

task check;
 input cond;
 input [8*48-1:0] msg;
 begin
  if (cond) $display("  ok   %0s", msg);
  else begin $display("  FAIL %0s", msg); err = err + 1; end
 end
endtask

// ---------------- in_cond ----------------
reg din = 0;
wire lv, pu;
in_cond u_in(clk, rst, tick_1k, din, lv, pu);
integer pulses = 0;
always @(posedge clk) if (pu) pulses = pulses + 1;

// ---------------- bin2bcd ----------------
reg [7:0] bin = 0;
wire [11:0] bcd;
bin2bcd u_bcd(bin, bcd);

// ---------------- lock_drv ----------------
reg lock = 0;
wire servo;
lock_drv u_lock(clk, rst, lock, servo);

// ---------------- drum_drv (10 kHz로 줄여 시험) ----------------
reg dclk = 0;
always #50 dclk = ~dclk;          // 10 kHz
reg [3:0] c10 = 0;
wire dt1k = (c10 == 9);
always @(posedge dclk) c10 <= dt1k ? 0 : c10 + 1;
reg [2:0] dmode = D_STOP;
reg [1:0] dlv = 2'd3;
reg dweak = 0;
wire [3:0] step;
wire [1:0] ddir;
wire [2:0] dspd;
wire ramping;
drum_drv #(.CLK_HZ(10000)) u_drum(dclk, rst, dt1k, dmode, dlv, dweak, step, ddir, dspd, ramping);

// ---------------- lcd_drv + HD44780 모델 ----------------
reg [127:0] l1 = "HELLO WASHER 18 ";
reg [127:0] l2 = "TOTAL LEFT 41:00";
wire le, lrs, lrw;
wire [7:0] ld;
lcd_drv u_lcd(clk, rst, l1, l2, le, lrs, lrw, ld);
reg [7:0] ddram [0:127];
reg [6:0] ac = 0;
integer ncmd = 0;
reg [7:0] cmds [0:7];
always @(negedge le) if (!rst) begin
 if (!lrs) begin
  if (ncmd < 8) cmds[ncmd] = ld;
  ncmd = ncmd + 1;
  if (ld[7]) ac = ld[6:0];
 end
 else begin ddram[ac] = ld; ac = ac + 1; end
end

// ---------------- adc_if + AD7478 모델 (앞 0 네 개, 데이터 8, 뒤 0 네 개) ----------------
reg [7:0] adc_val = 8'd147;
wire cs, sck, turbid;
wire [7:0] turb;
wire [15:0] raw16;
reg sdo = 0;
reg [15:0] frm;
integer bi;
adc_if u_adc(clk, rst, tick_1k, 1'b0, cs, sck, 1'b0, sdo, turb, turbid, raw16);
always @(negedge cs) begin frm = {4'b0000, adc_val, 4'b0000}; bi = 15; sdo = frm[15]; end
always @(negedge sck) if (!cs) begin bi = bi - 1; sdo = (bi >= 0) ? frm[bi] : 1'b0; end

// ---------------- 시험 순서 ----------------
reg [8*16-1:0] r0, r1;
always begin
 #3 rst = 0;

 $display("[in_cond] 튀는 입력 무시, 8 ms 이상 유지 -> 펄스 1번");
 repeat (5) begin din = 1; #3000; din = 0; #2000; end     // 3 ms 튐 x5
 check(pulses == 0, "3 ms bounce ignored");
 din = 1; #20000;
 check(pulses == 1 && lv == 1, "20 ms press -> one pulse");
 din = 0; #20000;
 check(lv == 0 && pulses == 1, "release -> level 0, no pulse");

 $display("[bin2bcd] 0~255 전부");
 n = 0;
 for (i = 0; i < 256; i = i + 1) begin
  bin = i; #1;
  if (bcd[11:8] * 100 + bcd[7:4] * 10 + bcd[3:0] != i) n = n + 1;
 end
 check(n == 0, "all 256 values");

 $display("[lock_drv] 프레임 20000, 풀림 700, 잠김 1500 클럭");
 @(posedge servo); t0 = $time; @(negedge servo); hi = $time - t0; @(posedge servo); n = $time - t0;
 check(hi == 700 && n == 20000, "open pulse 700 / frame 20000");
 lock = 1; @(posedge servo); @(posedge servo); t0 = $time; @(negedge servo); hi = $time - t0;
 check(hi == 1500, "lock pulse 1500");

 $display("[drum_drv] 정지 0000, 세탁 정3-멈춤1-역3, 탈수 가속");
 dmode = D_STOP; #100000;
 check(step == 4'b0000 && ddir == 0, "stop -> coils off");
 dmode = D_WASH; #1000000;                                   // 1 s
 check(ddir == 1 && step != 0, "wash 1 s: forward");
 #2500000;                                                   // 3.5 s
 check(ddir == 0 && step == 0, "wash 3.5 s: pause");
 #1000000;                                                   // 4.5 s
 check(ddir == 2, "wash 4.5 s: reverse");
 dmode = D_SPIN; #100;
 check(ramping == 1 && dspd == 0, "spin start: speed 0, ramping");
 #1500000;
 check(ramping == 0 && dspd == 7, "spin 1.5 s: speed 7 (strong)");
 dweak = 1; #1000;
 check(dspd == 3, "weak spin -> speed 3");
 dmode = D_LOOSE; dweak = 0; #1000000;
 check(ddir == 1, "loose 1 s: forward");
 #4000000;
 check(ddir == 2, "loose 5 s: reverse");

 $display("[lcd_drv] 초기화 명령 순서와 32글자");
 wait (ncmd >= 9); #200000;
 $display("        cmds %h %h %h %h %h %h %h %h", cmds[0], cmds[1], cmds[2], cmds[3], cmds[4], cmds[5], cmds[6], cmds[7]);
 check(cmds[0] == 8'h38 && cmds[1] == 8'h38 && cmds[2] == 8'h38 && cmds[3] == 8'h0C &&
       cmds[4] == 8'h06 && cmds[5] == 8'h01 && cmds[6] == 8'h80, "init 38 38 38 0C 06 01 80");
 for (i = 0; i < 16; i = i + 1) begin
  r0[127 - 8*i -: 8] = ddram[i];
  r1[127 - 8*i -: 8] = ddram[64 + i];
 end
 $display("        LCD |%s|", r0);
 $display("        LCD |%s|", r1);
 check(r0 == l1 && r1 == l2, "DDRAM rows == buffer");

 $display("[adc_if] 모델 값 147(CdS 가림) -> turb 147, 탁함");
 #300000;
 $display("        raw16 = %h, turb = %0d", raw16, turb);
 check(turb == 147 && turbid == 1, "covered: ADC 147 < TH 193 -> dirty");
 adc_val = 8'd240; #300000;
 check(turb == 240 && turbid == 0, "bright: ADC 240 >= TH 193 -> clear");

 if (err == 0) $display("UNITS PASS"); else $display("UNITS FAIL: %0d", err);
 $finish;
end

endmodule
