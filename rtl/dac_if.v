// 병렬 듀얼 8비트 DAC 쓰기 -> 전압계 막대(수위)
// AD7302형 쓰기 순서: A_B·데이터 세팅 -> CSN=0 -> WRN=0 -> WRN=1(래치) -> CSN=1, LDACN=0 고정
// 전압계가 어느 채널에 붙었는지 몰라도 되도록 10 ms마다 A, B 두 채널에 같은 값을 번갈아 쓴다.
module dac_if(clk, rst, tick_1k, val, dac_d, dac_csn, dac_wrn, dac_ldacn, dac_ab);
input clk, rst, tick_1k;
input [7:0] val;
output reg [7:0] dac_d;
output reg dac_csn, dac_wrn, dac_ab;
output dac_ldacn;

assign dac_ldacn = 1'b0;

reg [3:0] t10;     // 1 ms x 10
reg [2:0] ph;      // 0 쉬는 중, 1~5 쓰기 단계 (한 단계 = 1클럭 = 1 us)

always @(posedge clk or posedge rst) begin
 if (rst) t10 <= 0;
 else if (tick_1k) t10 <= (t10 == 4'd9) ? 4'd0 : t10 + 1;
end

wire go = tick_1k && (t10 == 4'd9);

always @(posedge clk or posedge rst) begin
 if (rst) begin ph <= 0; dac_d <= 0; dac_csn <= 1; dac_wrn <= 1; dac_ab <= 0; end
 else case (ph)
  3'd0: if (go) begin ph <= 1; dac_d <= val; dac_ab <= ~dac_ab; end
  3'd1: begin ph <= 2; dac_csn <= 0; end
  3'd2: begin ph <= 3; dac_wrn <= 0; end
  3'd3: begin ph <= 4; dac_wrn <= 1; end
  3'd4: begin ph <= 0; dac_csn <= 1; end
  default: ph <= 0;
 endcase
end

endmodule
