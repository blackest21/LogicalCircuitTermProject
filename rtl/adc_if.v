// SPI ADC로 CdS 값 읽기 -> 밝기 turb(ADC 값 그대로, 가리면 작아짐), 판정 turbid
// 보드 사양: SPI ADC 1채널 8비트 1 MHz 샘플링 -> ADI AD7478 (DAC도 같은 회사 AD7302)
// AD7478 한 프레임 = SCLK 16개: CS가 내려갈 때 첫 0, 이후 SCLK 하강 엣지마다 한 비트
//   0 0 0 0 | D7 D6 D5 D4 D3 D2 D1 D0 | 0 0 0 0   (앞 0 네 개, 데이터 8비트, 뒤 0 네 개)
// 50 ms마다 1회: CS=0 -> SCLK 16번(500 kHz, AD7478 허용 10 kHz~20 MHz) -> 상승 엣지에서 수집 -> CS=1
// AD7478은 명령 입력이 없어 DIN을 쓰지 않는다. 두 데이터 핀 모두 입력으로만 둔다.
module adc_if(clk, rst, tick_1k, force_t, spi_cs, spi_sck, spi_din, spi_dout, turb, turbid, raw16);
input clk, rst, tick_1k, force_t, spi_din, spi_dout;
output reg spi_cs, spi_sck;                 // 칩 선택(0일 때 통신), 통신 클럭
output reg [7:0] turb;                      // 최근 4회 평균(0~255, 클수록 밝음)
output turbid;                              // 1이면 물이 탁함
output reg [15:0] raw16;     // 마지막 프레임 원본(보드에서 데이터 위치 맞출 때 7-segment로 본다)

parameter NBIT     = 16;   // 한 프레임 SCLK 수
parameter DATA_LSB = 5;    // 상승 엣지 k번째(1~16) 수집 비트가 sh[16-k]. AD7478의 D0는 11번째 -> sh[5]
parameter USE_DOUT = 1;    // 1: SPI_DOUT에서 읽음, 0: SPI_DIN에서 읽음
parameter TH       = 193;  // turb < TH 이면 탁함. 보드에서 밝을 때 약 240(93%), 가리면 약 147(57%)의 가운데(약 75%)

wire sdi = (USE_DOUT) ? spi_dout : spi_din;

reg [5:0]  t50;                             // 50 ms를 센다
reg [4:0]  bitn;                            // 받은 비트 수
reg        busy;                            // 통신 중
reg [15:0] sh;                              // 받은 비트를 모으는 시프트 레지스터
reg [7:0]  r0, r1, r2;                      // 앞에서 읽은 값 3개

always @(posedge clk or posedge rst) begin
 if (rst) t50 <= 0;
 else if (tick_1k) t50 <= (t50 == 6'd49) ? 6'd0 : t50 + 1;
end

wire go = tick_1k && (t50 == 6'd49) && !busy;  // 50 ms마다 통신 시작
wire [7:0] raw = sh[DATA_LSB +: 8];         // 16비트 중 데이터 8비트만 꺼낸다

// SCLK: 쉴 때 1, 2클럭마다 반전(1 MHz -> 500 kHz). 상승 엣지에서 표본
always @(posedge clk or posedge rst) begin
 if (rst) begin busy <= 0; spi_cs <= 1; spi_sck <= 1; bitn <= 0; sh <= 0; end
 else if (go) begin busy <= 1; spi_cs <= 0; spi_sck <= 1; bitn <= 0; end  // CS를 0으로 내려 시작
 else if (busy) begin
  if (spi_sck) begin
   if (bitn == NBIT) begin busy <= 0; spi_cs <= 1; end  // 16비트를 다 받으면 끝
   else spi_sck <= 0;
  end
  else begin
   spi_sck <= 1;                            // SCLK 상승 엣지에서
   sh <= {sh[14:0], sdi};                   // 한 비트를 오른쪽 끝에 넣는다
   bitn <= bitn + 1;
  end
 end
end

// 최근 4개 평균
wire [9:0] avg4 = {2'b00, raw} + {2'b00, r0} + {2'b00, r1} + {2'b00, r2};  // 값 4개의 합
wire done = busy && spi_sck && (bitn == NBIT);  // 한 프레임을 다 받은 순간
always @(posedge clk or posedge rst) begin
 if (rst) begin r0 <= 8'hFF; r1 <= 8'hFF; r2 <= 8'hFF; turb <= 8'hFF; raw16 <= 0; end   // 처음엔 밝음(깨끗)으로 시작
 else if (done) begin
  raw16 <= sh;                              // 점검 화면용 원본 저장
  r0 <= raw; r1 <= r0; r2 <= r1;            // 오래된 값을 한 칸씩 민다
  turb <= avg4[9:2];                     // 이번 값 + 앞의 3개 평균
 end
end

assign turbid = force_t || (turb < TH);   // CdS를 가려 값이 내려가면 탁함

endmodule
