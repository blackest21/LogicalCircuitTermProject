// 보드 점검용 최상위 (washer_top과 포트가 같아 xdc를 그대로 쓴다. Vivado에서 Set as Top만 바꾼다)
// 장치를 하나씩 확인하고, 보드에서 맞출 값(스텝 최고 속도, 서보 방향, ADC 데이터 위치, 7-seg 극성)을 정한다.
//
//  DIP8      : 0이면 리셋
//  DIP1~3    : 드럼 모드 0 정지, 1 풀기, 2 세탁, 3 섬세, 4 탈수, 5 재배치
//  DIP4~5    : 탈수 세기 (00 없음/01 약/10 중/11 강) -> 탈수 모드에서 최고 속도 확인
//  DIP6      : 서보 잠금(1) / 풀림(0)
//  DIP7      : 0 = 8자리에 키·드럼 표시, 1 = ADC 원본 프레임(16진) + turb
//  키        : 누르면 키음, 8자리 D1-D2와 1자리에 키 번호, LCD 2행에 키 번호
//  LED1~8    : DIP 1~8 상태,  F_LED1~4 : 키 1~4를 누르고 있는 동안 빨/초/파/흰
//  DAC       : CdS 값(turb, 가리면 작아짐)을 보내서 손으로 가리면 전압계 막대가 줄어든다
module board_test_top(clk, key, dip, led, ar_seg, ar_com, seg, f_r, f_g, f_b,
  lcd_e, lcd_rs, lcd_rw, lcd_d, servo, step, piezo,
  dac_d, dac_csn, dac_wrn, dac_ldacn, dac_ab, spi_cs, spi_sck, spi_din, spi_dout);

input clk;
inout [11:0] key;          // 행렬 모드에서만 일부를 구동
input [7:0] dip;
output [7:0] led;
output [7:0] ar_seg, ar_com, seg;
output [3:0] f_r, f_g, f_b;
output lcd_e, lcd_rs, lcd_rw;
output [7:0] lcd_d;
output servo, piezo;
output [3:0] step;
output [7:0] dac_d;
output dac_csn, dac_wrn, dac_ldacn, dac_ab;
output spi_cs, spi_sck;
input spi_din, spi_dout;

parameter CLK_HZ = 1000000;
parameter KEY_MODE = 0;    // 0 개별 핀, 1 행렬 스캔 (washer_top과 같은 값으로)

reg [1:0] rs;
always @(posedge clk or negedge dip[7]) begin
 if (!dip[7]) rs <= 2'b11;                  // DIP8을 내리면 바로 리셋
 else rs <= {rs[0], 1'b0};
end
wire rst = rs[1];

wire tick_1k, tick_1s, tick_m, blink, alt2s;
tick_gen #(.CLK_HZ(CLK_HZ)) u_tick(clk, rst, 1'b0, tick_1k, tick_1s, tick_m, blink, alt2s);

wire [11:0] klv, kp;
wire [6:0] dlv, dpu;
// 키 입력 앞단: KEY_MODE 0 = 키마다 핀 하나(기본), 1 = 4x3 행렬 스캔 (key_in.v 참고)
wire [11:0] kraw, k_oe, k_o;
key_in #(.KEY_MODE(KEY_MODE)) u_kin(clk, rst, tick_1k, key, kraw, k_oe, k_o);
genvar g;
generate
 for (g = 0; g < 12; g = g + 1) begin : g_kpin
  assign key[g] = (k_oe[g]) ? k_o[g] : 1'bz;
 end
endgenerate
generate
 for (g = 0; g < 12; g = g + 1) begin : g_key
  in_cond u_k(clk, rst, tick_1k, kraw[g], klv[g], kp[g]);
 end
 for (g = 0; g < 7; g = g + 1) begin : g_dip
  in_cond u_d(clk, rst, tick_1k, dip[g], dlv[g], dpu[g]);
 end
endgenerate

wire [3:0] key_code;
wire key_hit;
key_enc u_kenc(kp, key_code, key_hit);
reg [3:0] last_key;                         // 마지막에 누른 키 번호
always @(posedge clk or posedge rst) begin
 if (rst) last_key <= 0;
 else if (key_hit) last_key <= key_code;
end

// 드럼·서보·부저
wire [1:0] dir;
wire [2:0] spd;
wire ramping;
drum_drv #(.CLK_HZ(CLK_HZ)) u_drum(clk, rst, tick_1k, dlv[2:0], dlv[4:3], 1'b0, step, dir, spd, ramping);  // DIP1~3 동작 종류, DIP4~5 탈수 세기
lock_drv #(.CLK_HZ(CLK_HZ)) u_lock(clk, rst, dlv[5], servo);  // DIP6: 잠김 / 풀림
buzzer   #(.CLK_HZ(CLK_HZ)) u_buz(clk, rst, tick_1k, key_hit, 1'b0, 1'b0, 1'b0, 1'b0, 1'b0, piezo);  // 키를 누르면 키음만 낸다

// ADC -> DAC
wire [7:0] turb;
wire turbid;
wire [15:0] raw16;
adc_if u_adc(clk, rst, tick_1k, 1'b0, spi_cs, spi_sck, spi_din, spi_dout, turb, turbid, raw16);
dac_if u_dac(clk, rst, tick_1k, turb, dac_d, dac_csn, dac_wrn, dac_ldacn, dac_ab);  // 수위 대신 CdS 값을 막대로 보인다

// 7-segment
wire [11:0] b_k, b_t;
bin2bcd u_bk({4'd0, last_key}, b_k);
bin2bcd u_bt(turb, b_t);
wire [4:0] dch = (dir == 2'd1) ? 5'd15 : (dir == 2'd2) ? 5'd16 : 5'd17;  // F 정회전, r 역회전, - 정지
wire [39:0] v_key = {1'b0, b_k[7:4], 1'b0, b_k[3:0], 5'd18, 5'd18, 5'd18, 5'd18, dch, 2'b00, spd};
wire [39:0] v_adc = {1'b0, raw16[15:12], 1'b0, raw16[11:8], 1'b0, raw16[7:4], 1'b0, raw16[3:0],
                     5'd18, 1'b0, b_t[11:8], 1'b0, b_t[7:4], 1'b0, b_t[3:0]};
seg8_scan u_scan(clk, rst, tick_1k, (dlv[6]) ? v_adc : v_key, 8'b0000_0000, ar_seg, ar_com);  // DIP7: ADC 화면 / 키 화면
seg_dec u_one({1'b0, last_key}, 1'b0, seg);

// LCD
wire [127:0] line1 = {"BOARD TEST ADC", 4'h3, b_t[7:4], 4'h3, b_t[3:0]};  // 1행: CdS 값
wire [127:0] line2 = {"KEY ", 4'h3, b_k[7:4], 4'h3, b_k[3:0], " SPD", 5'b00110, spd, " DIR", 6'b001100, dir};  // 2행: 키 번호, 속도, 방향
lcd_drv #(.CLK_HZ(CLK_HZ)) u_ldrv(clk, rst, line1, line2, lcd_e, lcd_rs, lcd_rw, lcd_d);

// LED
assign led = {1'b1, dlv};                   // LED1~7은 DIP 상태, LED8은 항상 켜짐
assign f_r = {klv[3], 2'b00, klv[0]};       // 키 1번과 4번: 빨강
assign f_g = {klv[3], 1'b0, klv[1], 1'b0};  // 키 2번과 4번: 초록
assign f_b = {klv[3], klv[2], 2'b00};       // 키 3번과 4번: 파랑(4번은 흰색)

endmodule
