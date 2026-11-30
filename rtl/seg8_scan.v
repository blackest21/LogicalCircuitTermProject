// 8자리 7-segment 다이내믹 스캔: 1 ms마다 자리 하나씩 (8자리 = 125 Hz)
// chars = {D1, D2, ..., D8} 각 5비트, dps[7] = D1의 점
// 4주차 자료: 세그먼트는 1이 켜짐, 자리 선택(common)은 0이 선택 -> SEG_ON = 1, DIG_ON = 0
module seg8_scan(clk, rst, tick_1k, chars, dps, seg, com);
input clk, rst, tick_1k;
input [39:0] chars;
input [7:0] dps;
output [7:0] seg;      // {a,b,c,d,e,f,g,dp}
output [7:0] com;      // com[0] = AR_SEG_S0 = 맨 왼쪽(D1)

parameter SEG_ON = 1;
parameter DIG_ON = 0;

reg [2:0] idx;
always @(posedge clk or posedge rst) begin
 if (rst) idx <= 0;
 else if (tick_1k) idx <= idx + 1;
end

wire [4:0] ch = chars[39 - 5*idx -: 5];
wire dp = dps[7 - idx];
wire [7:0] pat;
seg_dec u_dec(ch, dp, pat);

assign seg = (SEG_ON) ? pat : ~pat;
wire [7:0] onehot = 8'b0000_0001 << idx;
assign com = (DIG_ON) ? onehot : ~onehot;

endmodule
