// LED 8개: 예약·급수·가열·세탁·헹굼·배수·탈수·문잠김 (지난 단계 켜짐, 현재 단계 깜박, 남은 단계 꺼짐)
// Full Color LED: 1 운전 상태, 2 수온, 3 탁도, 4 문
module led_status(state, resume_state, lock, warn_on, no_heat, spin_only, lvl, temp, turbid, blink, led, fr, fg, fb);

`include "washer_defs.vh"

input [4:0] state, resume_state;
input lock, warn_on, turbid, blink;
input no_heat;                   // 냉수(가열 단계를 건너뜀): LED3을 지난 단계로 켜지 않는다
input spin_only;                 // 탈수만 코스(배수 -> 탈수만 지남): LED6·LED7만 지난 단계로 켠다
input [7:0] lvl;
input [6:0] temp;
output reg [7:0] led;            // led[0] = LED_D1
output reg [3:0] fr, fg, fb;     // [0] = F_LED1

// 진행 순서: 1 급수, 2 가열, 3 세탁, 4 배수, 5 헹굼, 6 탈수, 7 끝
wire [4:0] st = (state == S_PAUSE || state == S_ERR) ? resume_state : state;
reg [2:0] rank;
always @(*) begin
 case (st)
  S_FILL:  rank = 3'd1;
  S_HEAT:  rank = 3'd2;
  S_WASH:  rank = 3'd3;
  S_DRAIN: rank = 3'd4;
  S_RFILL, S_RINSE, S_CHECK, S_RDRAIN: rank = 3'd5;
  S_LOOSE, S_SPIN, S_BAL: rank = 3'd6;
  S_STOP, S_UNLOCK, S_DONE: rank = 3'd7;
  default: rank = 3'd0;
 endcase
end

// rank r 의 LED 위치: 1->LED2, 2->LED3, 3->LED4, 4->LED6, 5->LED5, 6->LED7
function [7:0] pos;
 input [2:0] r;
 case (r)
  3'd1: pos = 8'b0000_0010;
  3'd2: pos = 8'b0000_0100;
  3'd3: pos = 8'b0000_1000;
  3'd4: pos = 8'b0010_0000;
  3'd5: pos = 8'b0001_0000;
  3'd6: pos = 8'b0100_0000;
  default: pos = 8'b0000_0000;
 endcase
endfunction

integer i;
reg [7:0] past;
always @(*) begin
 past = 8'd0;
 for (i = 1; i < 7; i = i + 1)
  if (i < rank && !(no_heat && i == 2) && !(spin_only && i != 4 && i != 6)) past = past | pos(i);
 led = past | ((blink) ? pos(rank) : 8'd0);
 if (state == S_DELAY) led[0] = blink;
 if (state == S_CANCEL) led[5] = blink;
 led[7] = lock;
end

// F_LED1 운전, F_LED2 수온, F_LED3 탁도, F_LED4 문
always @(*) begin
 fr = 4'b0000; fg = 4'b0000; fb = 4'b0000;
 // 1: 대기 흰색, 동작 파랑, 일시정지·경고 노랑 깜박, 완료 초록, 오류 빨강 깜박
 case (state)
  S_IDLE:   begin fr[0] = 1; fg[0] = 1; fb[0] = 1; end
  S_DONE:   fg[0] = 1;
  S_ERR:    fr[0] = blink;
  S_PAUSE:  begin fr[0] = blink; fg[0] = blink; end
  S_CANCEL: fr[0] = 1;
  default:  if (warn_on) begin fr[0] = blink; fg[0] = blink; end
            else fb[0] = 1;
 endcase
 // 2: 물이 있을 때만. <25 파랑, <40 청록, <50 노랑, 그 이상 빨강
 if (lvl != 0) begin
  if (temp < 7'd25) fb[1] = 1;
  else if (temp < 7'd40) begin fg[1] = 1; fb[1] = 1; end
  else if (temp < 7'd50) begin fr[1] = 1; fg[1] = 1; end
  else fr[1] = 1;
 end
 // 3: 헹굼·판정 중에만. 탁함 빨강, 깨끗 초록
 if (state == S_RFILL || state == S_RINSE || state == S_CHECK || state == S_RDRAIN) begin
  if (turbid) fr[2] = 1; else fg[2] = 1;
 end
 // 4: 잠김 빨강, 풀림 초록
 if (lock) fr[3] = 1; else fg[3] = 1;
end

endmodule
