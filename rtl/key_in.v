// 키 입력 앞단: 개별 핀(KEY_MODE = 0, 기본) 또는 4x3 행렬 스캔(KEY_MODE = 1)
// 핀맵 xlsx "KEY PAD" 열: KEY06~KEY12 핀이 행렬선을 겸한다
//   행 r00 r01 r02 r03 = KEY09 KEY08 KEY07 KEY06 = pin[8] pin[7] pin[6] pin[5]
//   열 c00 c01 c02     = KEY12 KEY11 KEY10       = pin[11] pin[10] pin[9]
// 행렬: 1 ms마다 행 하나만 ACT 레벨로 구동하고(나머지 행은 Z), 그 행이 끝나는 순간 열 3개를 읽는다(4행 = 4 ms).
//   키 번호 = r*3 + c + 1 로 가정(r00 = 윗줄 1 2 3, c00 = 왼쪽 열, r03 = 아랫줄 * 0 #).
//   보드에서 번호가 다르게 나오면 아래 m[...] 줄의 인덱스만 바꾼다.
//   열 동기화(2클럭)보다 행 시간이 길어야 하므로 CLK_HZ >= 3000에서 쓴다(보드 1 MHz는 1000클럭).
module key_in(clk, rst, tick_1k, pin, raw, oe, o);
input clk, rst, tick_1k;
input [11:0] pin;
output [11:0] raw;        // 키별 레벨, 누르면 1 -> in_cond
output [11:0] oe;         // 1인 핀만 o로 구동 (최상위의 삼상태 버퍼)
output [11:0] o;

parameter KEY_MODE = 0;   // 0 개별 핀, 1 행렬 스캔
parameter ACT = 1;        // 행렬: 구동 레벨 = 눌림 레벨 (개별 키가 "누르면 1"이라 1로 둠)

reg [1:0] row;                              // 지금 읽는 행(0~3)
reg [11:0] m;                               // 행렬로 읽은 키 12개
reg [2:0] cs0, cs1;                         // 열 입력 동기화용

wire [2:0] col = {pin[9], pin[10], pin[11]};   // {c02, c01, c00}
wire [2:0] hit = (ACT) ? cs1 : ~cs1;          // hit[c] = 지금 행의 c열 키가 눌림

always @(posedge clk or posedge rst) begin
 if (rst) begin cs0 <= 0; cs1 <= 0; end
 else begin cs0 <= col; cs1 <= cs0; end
end

always @(posedge clk or posedge rst) begin
 if (rst) begin row <= 0; m <= 0; end
 else if (tick_1k) begin
  m[row*3 +: 3] <= hit;                     // 지금 행의 키 3개를 저장
  row <= row + 1;                           // 1 ms마다 다음 행으로
 end
end

assign raw = (KEY_MODE) ? m : pin;          // 행렬 방식이면 읽은 값, 아니면 핀을 그대로
assign oe  = (KEY_MODE) ? (12'b0001_0000_0000 >> row) : 12'b0;   // r00 = pin[8] ... r03 = pin[5]
assign o   = (ACT) ? 12'hfff : 12'h000;

endmodule
