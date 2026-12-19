// 드럼(스텝모터) 드라이버: 모드별 좌우 패턴과 탈수 가속
// step = {A, B, /A, /B}, 1상 여자. 정방향은 6주차 dip=1 방향({s[2:0], s[3]}: 1000 -> 0001 -> 0010 -> 0100)
// dir  : 0 정지, 1 정방향(F), 2 역방향(r)      spd : 계기판 D8에 보일 속도 번호
module drum_drv(clk, rst, tick_1k, mode, spin_lv, spin_weak, step, dir, spd, ramping);

`include "washer_defs.vh"

input clk, rst, tick_1k, spin_weak;
input [2:0] mode;                           // washer_ctrl이 보낸 드럼 동작 종류
input [1:0] spin_lv;
output [3:0] step;                          // 모터 코일 4개
output reg [1:0] dir;
output [2:0] spd;
output ramping;                             // 탈수 가속 중. FSM은 이때만 쏠림을 본다

parameter CLK_HZ = 1000000;
// 속도 단계별 한 스텝 클럭 수 = CLK_HZ / pps (탈조하면 이 값만 키운다)
localparam P0 = CLK_HZ / 50,  P1 = CLK_HZ / 75,  P2 = CLK_HZ / 100, P3 = CLK_HZ / 150,  // 50, 75, 100, 150 pps
           P4 = CLK_HZ / 200, P5 = CLK_HZ / 250, P6 = CLK_HZ / 300, P7 = CLK_HZ / 350;  // 200, 250, 300, 350 pps

reg [2:0]  prev_mode;                       // 한 클럭 전 동작 종류
reg [13:0] pt;          // 패턴 안 위치(ms)
reg [7:0]  rt;          // 가속 200 ms 카운터
reg [2:0]  spd_cur;     // 탈수 속도 단계
reg [2:0]  spd_sel;     // 지금 쓰는 속도 단계
reg [19:0] period, sc;                      // 한 스텝의 길이, 스텝 카운터
reg [3:0]  s;                               // 지금 켤 코일 하나

wire new_mode = (mode != prev_mode);        // 동작이 바뀐 순간
wire [2:0] spin_tgt = (spin_weak) ? 3'd3 : (spin_lv == 2'd1) ? 3'd3 : (spin_lv == 2'd2) ? 3'd5 : 3'd7;  // 목표 속도: 약 3단계, 중 5단계, 강 7단계
assign ramping = (mode == D_SPIN) && (spd_cur < spin_tgt);  // 아직 목표 속도가 아니면 가속 중

// 모드별 한 주기 길이(ms)
reg [13:0] cyc;
always @(*) begin
 case (mode)
  D_LOOSE: cyc = 14'd8000;   // 정2 멈춤2 역2 멈춤2
  D_WASH:  cyc = 14'd8000;   // 정3 멈춤1 역3 멈춤1
  D_DELI:  cyc = 14'd7000;   // 정1.5 멈춤2 역1.5 멈춤2
  D_BAL:   cyc = 14'd2000;   // 정1 역1
  default: cyc = 14'd1;
 endcase
end

always @(posedge clk or posedge rst) begin
 if (rst) prev_mode <= D_STOP;
 else prev_mode <= mode;
end

always @(posedge clk or posedge rst) begin
 if (rst) pt <= 0;
 else if (new_mode) pt <= 0;                // 동작이 바뀌면 패턴을 처음부터
 else if (tick_1k) pt <= (pt >= cyc - 1) ? 14'd0 : pt + 1;
end

// 방향과 속도 단계(조합)
always @(*) begin
 dir = 2'd0; spd_sel = 3'd0;
 case (mode)
  D_LOOSE: begin spd_sel = 3'd0; dir = (pt < 2000) ? 2'd1 : (pt < 4000) ? 2'd0 : (pt < 6000) ? 2'd2 : 2'd0; end  // 풀기: 정 2초, 멈춤 2초, 역 2초, 멈춤 2초
  D_WASH:  begin spd_sel = 3'd2; dir = (pt < 3000) ? 2'd1 : (pt < 4000) ? 2'd0 : (pt < 7000) ? 2'd2 : 2'd0; end  // 세탁: 정 3초, 멈춤 1초, 역 3초, 멈춤 1초
  D_DELI:  begin spd_sel = 3'd1; dir = (pt < 1500) ? 2'd1 : (pt < 3500) ? 2'd0 : (pt < 5000) ? 2'd2 : 2'd0; end  // 섬세: 정 1.5초, 멈춤 2초, 역 1.5초, 멈춤 2초
  D_BAL:   begin spd_sel = 3'd0; dir = (pt < 1000) ? 2'd1 : 2'd2; end  // 재배치: 정 1초, 역 1초
  D_SPIN:  begin spd_sel = spd_cur; dir = 2'd1; end  // 탈수: 한 방향으로만
  default: begin spd_sel = 3'd0; dir = 2'd0; end
 endcase
end

// 탈수 가속: 0부터 200 ms마다 +1, 목표까지 (약하게 바뀌면 바로 낮춘다)
always @(posedge clk or posedge rst) begin
 if (rst) begin spd_cur <= 0; rt <= 0; end
 else if (mode != D_SPIN) begin spd_cur <= 0; rt <= 0; end  // 탈수가 아니면 속도를 0단계로
 else if (spd_cur > spin_tgt) spd_cur <= spin_tgt;  // 약한 탈수로 바뀌면 바로 낮춘다
 else if (tick_1k) begin
  if (rt == 8'd199) begin                   // 0.2초마다
   rt <= 0;
   if (spd_cur < spin_tgt) spd_cur <= spd_cur + 1;  // 한 단계 빠르게
  end
  else rt <= rt + 1;
 end
end

always @(*) begin
 case (spd_sel)
  3'd0: period = P0;
  3'd1: period = P1;
  3'd2: period = P2;
  3'd3: period = P3;
  3'd4: period = P4;
  3'd5: period = P5;
  3'd6: period = P6;
  default: period = P7;
 endcase
end

// 스텝 주기마다 상을 한 칸 돌린다
always @(posedge clk or posedge rst) begin
 if (rst) begin sc <= 0; s <= 4'b1000; end
 else if (dir == 2'd0) sc <= 0;
 else if (sc >= period - 1) begin           // 한 스텝 시간이 되면
  sc <= 0;
  if (dir == 2'd1) s <= {s[2:0], s[3]};     // 정방향: 왼쪽으로 한 칸 돌린다
  else s <= {s[0], s[3:1]};                 // 역방향: 오른쪽으로 한 칸 돌린다
 end
 else sc <= sc + 1;
end

assign step = (dir == 2'd0) ? 4'b0000 : s;    // 멈출 때는 코일 전류를 끊는다
assign spd  = (mode == D_SPIN) ? spd_cur : (mode == D_STOP) ? 3'd0 : 3'd1;  // 7-segment에 보일 속도 단계

endmodule
