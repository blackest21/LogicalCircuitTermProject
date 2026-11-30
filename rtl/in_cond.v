// 입력 정리: 2단 동기화(11주차 trigger) + 8 ms 디바운스 + 상승 엣지 펄스
// level : 정리된 레벨(DIP용)   pulse : 눌린 순간 1클럭(키용)
module in_cond(clk, rst, tick_1k, d_in, level, pulse);
input clk, rst, tick_1k, d_in;
output reg level;
output pulse;

reg s0, s1, prev;
reg [2:0] cnt;

always @(posedge clk or posedge rst) begin
 if (rst) begin s0 <= 0; s1 <= 0; end
 else begin s0 <= d_in; s1 <= s0; end
end

// 1 ms마다 표본: 8번 연속 다르면 값을 바꾼다
always @(posedge clk or posedge rst) begin
 if (rst) begin cnt <= 0; level <= 0; end
 else if (tick_1k) begin
  if (s1 == level) cnt <= 0;
  else if (cnt == 3'd7) begin level <= s1; cnt <= 0; end
  else cnt <= cnt + 1;
 end
end

always @(posedge clk or posedge rst) begin
 if (rst) prev <= 0;
 else prev <= level;
end

assign pulse = level & ~prev;

endmodule
