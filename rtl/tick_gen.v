// 시간 틱: 1 MHz 클럭 하나에서 enable 펄스만 만든다(분주 클럭 없음).
// tick_1k : 1 ms마다 1클럭      tick_1s : 실제 1초마다 1클럭
// tick_m  : 기계 1초마다 1클럭 (fast=1이면 16 ms, 아니면 1000 ms)
// blink   : 250 ms마다 반전(2 Hz 깜박임)   alt2s : 2초마다 반전(LCD 번갈아 표시)
module tick_gen(clk, rst, fast, tick_1k, tick_1s, tick_m, blink, alt2s);
input clk, rst, fast;                       // fast = DIP5(빠른 시연)
output tick_1k, tick_1s, tick_m;
output reg blink, alt2s;

parameter CLK_HZ = 1000000;
localparam DIV = (CLK_HZ / 1000 < 1) ? 1 : CLK_HZ / 1000;  // 1 ms에 해당하는 클럭 수(1 MHz면 1000)

reg [19:0] c1;      // clk  -> 1 ms
reg [9:0]  cm;      // 1 ms -> 기계 1초
reg [9:0]  cs;      // 1 ms -> 실제 1초
reg [7:0]  cb;      // 1 ms -> 250 ms
reg [2:0]  ca;      // 250 ms x 8 = 2 s

assign tick_1k = (c1 == DIV - 1);           // 1000클럭마다 1
assign tick_m  = tick_1k && (cm >= ((fast) ? 10'd15 : 10'd999));  // 빠른 시연이면 16 ms마다, 평소에는 1000 ms마다
assign tick_1s = tick_1k && (cs == 10'd999);  // DIP5와 관계없이 항상 1초마다

always @(posedge clk or posedge rst) begin
 if (rst) c1 <= 0;
 else if (tick_1k) c1 <= 0;
 else c1 <= c1 + 1;
end

always @(posedge clk or posedge rst) begin
 if (rst) cm <= 0;
 else if (tick_m) cm <= 0;
 else if (tick_1k) cm <= cm + 1;
end

always @(posedge clk or posedge rst) begin
 if (rst) cs <= 0;
 else if (tick_1s) cs <= 0;
 else if (tick_1k) cs <= cs + 1;
end

always @(posedge clk or posedge rst) begin
 if (rst) begin cb <= 0; ca <= 0; blink <= 0; alt2s <= 0; end
 else if (tick_1k) begin
  if (cb == 8'd249) begin                   // 250 ms마다
   cb <= 0;
   blink <= ~blink;                         // 깜박임 신호 반전
   ca <= ca + 1;
   if (ca == 3'd7) alt2s <= ~alt2s;         // 8번(2초)마다 LCD 번갈아 표시 신호 반전
  end
  else cb <= cb + 1;
 end
end

endmodule
