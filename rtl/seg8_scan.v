// 8자리 7-segment 다이내믹 스캔: 1 ms마다 자리 하나씩 (8자리 = 125 Hz)
// chars = {D1, D2, ..., D8} 각 5비트, dps[7] = D1의 점
// 4주차 자료: 세그먼트는 1이 켜짐, 자리 선택(common)은 0이 선택 -> SEG_ON = 1, DIG_ON = 0
module seg8_scan(clk, rst, tick_1k, chars, dps, seg, com);
input clk, rst, tick_1k;
input [39:0] chars;                         // 8자리 글자 코드
input [7:0] dps;
output [7:0] seg;      // {a,b,c,d,e,f,g,dp}
output [7:0] com;      // com[0] = AR_SEG_S0 = 맨 왼쪽(D1)

parameter SEG_ON = 1;                       // 1이면 획이 켜짐
parameter DIG_ON = 0;                       // 0이면 그 자리가 켜짐

reg [2:0] idx;                              // 지금 켜는 자리(0~7)
always @(posedge clk or posedge rst) begin
 if (rst) idx <= 0;
 else if (tick_1k) idx <= idx + 1;          // 1 ms마다 다음 자리로. 빨라서 모두 켜진 것처럼 보인다
end

wire [4:0] ch = chars[39 - 5*idx -: 5];     // 지금 자리의 글자를 꺼낸다
wire dp = dps[7 - idx];                     // 지금 자리의 소수점
wire [7:0] pat;
seg_dec u_dec(ch, dp, pat);                 // 글자를 획 모양으로

assign seg = (SEG_ON) ? pat : ~pat;
wire [7:0] onehot = 8'b0000_0001 << idx;    // 지금 자리만 1
assign com = (DIG_ON) ? onehot : ~onehot;   // 지금 자리만 0으로 켠다

endmodule
