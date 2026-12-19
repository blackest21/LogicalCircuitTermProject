// 입력 정리: 2단 동기화(11주차 trigger) + 8 ms 디바운스 + 상승 엣지 펄스
// level : 정리된 레벨(DIP용)   pulse : 눌린 순간 1클럭(키용)
module in_cond(clk, rst, tick_1k, d_in, level, pulse);
input clk, rst, tick_1k, d_in;
output reg level;                           // 흔들림을 없앤 값
output pulse;                               // 0에서 1로 바뀐 순간 1클럭만 1

reg s0, s1, prev;                           // s0, s1: 동기화용, prev: 한 클럭 전 값
reg [2:0] cnt;                              // 값이 다른 상태가 몇 번 이어졌는가

always @(posedge clk or posedge rst) begin
 if (rst) begin s0 <= 0; s1 <= 0; end
 else begin s0 <= d_in; s1 <= s0; end       // 플립플롭 두 개를 거쳐 클럭에 맞춘다
end

// 1 ms마다 표본: 8번 연속 다르면 값을 바꾼다
always @(posedge clk or posedge rst) begin
 if (rst) begin cnt <= 0; level <= 0; end
 else if (tick_1k) begin
  if (s1 == level) cnt <= 0;                // 지금 값과 같으면 다시 0부터
  else if (cnt == 3'd7) begin level <= s1; cnt <= 0; end  // 8번 연속 다르면 진짜 바뀐 것으로 본다
  else cnt <= cnt + 1;                      // 다른 횟수를 센다
 end
end

always @(posedge clk or posedge rst) begin
 if (rst) prev <= 0;
 else prev <= level;                        // 한 클럭 전 값을 기억한다
end

assign pulse = level & ~prev;               // 지금은 1, 직전은 0인 순간

endmodule
