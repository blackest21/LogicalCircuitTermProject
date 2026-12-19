// 병렬 듀얼 8비트 DAC 쓰기 -> 전압계 막대(수위)
// AD7302형 쓰기 순서: A_B·데이터 세팅 -> CSN=0 -> WRN=0 -> WRN=1(래치) -> CSN=1, LDACN=0 고정
// 전압계가 어느 채널에 붙었는지 몰라도 되도록 10 ms마다 A, B 두 채널에 같은 값을 번갈아 쓴다.
module dac_if(clk, rst, tick_1k, val, dac_d, dac_csn, dac_wrn, dac_ldacn, dac_ab);
input clk, rst, tick_1k;
input [7:0] val;                            // 현재 수위(0~255)
output reg [7:0] dac_d;
output reg dac_csn, dac_wrn, dac_ab;
output dac_ldacn;

parameter FS = 65;   // 막대 10칸이 모두 켜지기 시작하는 DAC 값(보드에서 수위 25% = 약 65). 일찍 차면 줄이고, 덜 차면 늘린다(최대 240)

// 막대는 절대값: 10칸 = 100%. 화면과 같은 %를 10으로 나눠 내림한 값이 켤 칸 수다
//   0~9% -> 0칸, 10~19% -> 1칸, ..., 50~59% -> 5칸(0~4번), 70% -> 7칸, 100% -> 10칸
wire [15:0] px = val * 8'd201;              // 수위를 %로: x*201>>9
wire [6:0] pct = px[15:9];            // 0~100 (x*201>>9, 255 -> 100), seg_fmt·lcd_fmt의 수위 %와 같은 식
wire [3:0] bars = (pct >= 100) ? 4'd10 : (pct >= 90) ? 4'd9 : (pct >= 80) ? 4'd8 : (pct >= 70) ? 4'd7 : (pct >= 60) ? 4'd6 :  // %를 10으로 나눠 내림한 값 = 켤 칸 수
                  (pct >= 50) ? 4'd5 : (pct >= 40) ? 4'd4 : (pct >= 30) ? 4'd3 : (pct >= 20) ? 4'd2 :
                  (pct >= 10) ? 4'd1 : 4'd0;
// n칸이 켜지는 구간(FS*n/10 ~ FS*(n+1)/10)의 가운데 값: FS*(2n+1)/20, 1/20은 13/256으로 근사
wire [31:0] code = (bars * 2 + 1) * FS * 13;  // 켤 칸 구간의 가운데 값. code[15:8]을 보낸다

assign dac_ldacn = 1'b0;

reg [3:0] t10;     // 1 ms x 10
reg [2:0] ph;      // 0 쉬는 중, 1~5 쓰기 단계 (한 단계 = 1클럭 = 1 us)

always @(posedge clk or posedge rst) begin
 if (rst) t10 <= 0;
 else if (tick_1k) t10 <= (t10 == 4'd9) ? 4'd0 : t10 + 1;  // 10 ms를 센다
end

wire go = tick_1k && (t10 == 4'd9);         // 10 ms마다 쓰기 시작

always @(posedge clk or posedge rst) begin
 if (rst) begin ph <= 0; dac_d <= 0; dac_csn <= 1; dac_wrn <= 1; dac_ab <= 0; end
 else case (ph)
  3'd0: if (go) begin ph <= 1; dac_d <= (bars == 0) ? 8'd0 : code[15:8]; dac_ab <= ~dac_ab; end  // 데이터를 준비하고 A, B 채널을 바꾼다
  3'd1: begin ph <= 2; dac_csn <= 0; end    // 칩 선택
  3'd2: begin ph <= 3; dac_wrn <= 0; end    // 쓰기 신호를 내린다
  3'd3: begin ph <= 4; dac_wrn <= 1; end    // 쓰기 신호를 올리면 DAC가 값을 저장한다
  3'd4: begin ph <= 0; dac_csn <= 1; end    // 칩 선택 해제
  default: ph <= 0;
 endcase
end

endmodule
