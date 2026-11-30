// Text LCD 드라이버 (HD44780 호환 가정, 8비트 모드, 쓰기만: RW = 0, busy flag 안 읽음)
// 초기화: 50 ms 대기 -> 0x38 x3 (5 ms 간격) -> 0x0C -> 0x06 -> 0x01(2 ms)
// 반복:   0x80 -> 1행 16글자 -> 0xC0 -> 2행 16글자 -> 20 ms 쉼
// 쓰기 1번: RS·데이터 세팅(1클럭) -> E = 1 (2 us) -> E = 0 -> 50 us 대기
module lcd_drv(clk, rst, line1, line2, lcd_e, lcd_rs, lcd_rw, lcd_d);
input clk, rst;
input [127:0] line1, line2;
output reg lcd_e, lcd_rs;
output lcd_rw;
output reg [7:0] lcd_d;

parameter CLK_HZ = 1000000;
localparam T_PWR  = CLK_HZ / 20;                                  // 50 ms
localparam T_INI  = CLK_HZ / 200;                                 // 5 ms
localparam T_CLR  = CLK_HZ / 500;                                 // 2 ms
localparam T_REST = CLK_HZ / 50;                                  // 20 ms
localparam T_CHR  = (CLK_HZ / 20000 < 2) ? 2 : CLK_HZ / 20000;    // 50 us
localparam T_E    = (CLK_HZ / 500000 < 1) ? 1 : CLK_HZ / 500000;  // 2 us

localparam P_PWR = 2'd0, P_SET = 2'd1, P_EH = 2'd2, P_WAIT = 2'd3;

assign lcd_rw = 1'b0;

reg [1:0]  ph;
reg [19:0] cnt;
reg        ini;
reg [5:0]  idx;

// 지금 보낼 바이트
reg rs_n;
reg [7:0] d_n;
reg [19:0] wt;
always @(*) begin
 if (ini) begin
  rs_n = 0;
  case (idx)
   6'd0, 6'd1, 6'd2: d_n = 8'h38;
   6'd3: d_n = 8'h0C;
   6'd4: d_n = 8'h06;
   default: d_n = 8'h01;
  endcase
  wt = (idx <= 6'd2) ? T_INI : (idx == 6'd5) ? T_CLR : T_CHR;
 end
 else begin
  if (idx == 6'd0)       begin rs_n = 0; d_n = 8'h80; end
  else if (idx <= 6'd16) begin rs_n = 1; d_n = line1[127 - 8*(idx - 1) -: 8]; end
  else if (idx == 6'd17) begin rs_n = 0; d_n = 8'hC0; end
  else                   begin rs_n = 1; d_n = line2[127 - 8*(idx - 18) -: 8]; end
  wt = (idx == 6'd33) ? T_REST : T_CHR;
 end
end

always @(posedge clk or posedge rst) begin
 if (rst) begin ph <= P_PWR; cnt <= 0; ini <= 1; idx <= 0; lcd_e <= 0; lcd_rs <= 0; lcd_d <= 0; end
 else case (ph)
  P_PWR: if (cnt >= T_PWR - 1) begin cnt <= 0; ph <= P_SET; end
         else cnt <= cnt + 1;
  P_SET: begin lcd_rs <= rs_n; lcd_d <= d_n; cnt <= 0; ph <= P_EH; end
  P_EH:  if (cnt >= T_E) begin lcd_e <= 0; cnt <= 0; ph <= P_WAIT; end
         else begin lcd_e <= 1; cnt <= cnt + 1; end
  P_WAIT: if (cnt >= wt - 1) begin
           cnt <= 0; ph <= P_SET;
           if (ini) begin
            if (idx == 6'd5) begin ini <= 0; idx <= 0; end
            else idx <= idx + 1;
           end
           else idx <= (idx == 6'd33) ? 6'd0 : idx + 1;
          end
          else cnt <= cnt + 1;
 endcase
end

endmodule
