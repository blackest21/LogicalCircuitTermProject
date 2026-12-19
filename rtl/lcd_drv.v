// Text LCD 드라이버 (HD44780 호환 가정, 8비트 모드, 쓰기만: RW = 0, busy flag 안 읽음)
// 초기화: 50 ms 대기 -> 0x38 x3 (5 ms 간격) -> 0x0C -> 0x06 -> 0x01(2 ms)
// 반복:   0x80 -> 1행 16글자 -> 0xC0 -> 2행 16글자 -> 20 ms 쉼
// 쓰기 1번: RS·데이터 세팅(1클럭) -> E = 1 (2 us) -> E = 0 -> 50 us 대기
module lcd_drv(clk, rst, line1, line2, lcd_e, lcd_rs, lcd_rw, lcd_d);
input clk, rst;
input [127:0] line1, line2;
output reg lcd_e, lcd_rs;                   // E가 1에서 0이 될 때 LCD가 값을 읽는다. RS 0 = 명령, 1 = 글자
output lcd_rw;
output reg [7:0] lcd_d;                     // LCD로 보내는 8비트

parameter CLK_HZ = 1000000;
localparam T_PWR  = CLK_HZ / 20;                                  // 50 ms
localparam T_INI  = CLK_HZ / 200;                                 // 5 ms
localparam T_CLR  = CLK_HZ / 500;                                 // 2 ms
localparam T_REST = CLK_HZ / 50;                                  // 20 ms
localparam T_CHR  = (CLK_HZ / 20000 < 2) ? 2 : CLK_HZ / 20000;    // 50 us
localparam T_E    = (CLK_HZ / 500000 < 1) ? 1 : CLK_HZ / 500000;  // 2 us

localparam P_PWR = 2'd0, P_SET = 2'd1, P_EH = 2'd2, P_WAIT = 2'd3;  // 전원 대기 -> 값 준비 -> E 켜기 -> 처리 시간 대기

assign lcd_rw = 1'b0;                       // 쓰기만 하므로 항상 0

reg [1:0]  ph;                              // 지금 쓰기 단계
reg [19:0] cnt;                             // 기다린 클럭 수
reg        ini;                             // 1이면 초기화 중
reg [5:0]  idx;                             // 몇 번째 바이트를 보내는가

// 지금 보낼 바이트
reg rs_n;                                   // 보낼 값의 종류(명령 또는 글자)
reg [7:0] d_n;                              // 보낼 값
reg [19:0] wt;                              // 보낸 뒤 기다릴 시간
always @(*) begin
 if (ini) begin                             // 초기화 명령 6개
  rs_n = 0;
  case (idx)
   6'd0, 6'd1, 6'd2: d_n = 8'h38;           // 8비트, 2줄 사용(3번 반복)
   6'd3: d_n = 8'h0C;                       // 화면 켜기, 커서 숨김
   6'd4: d_n = 8'h06;                       // 글자를 쓸 때마다 오른쪽으로
   default: d_n = 8'h01;                    // 화면 지우기
  endcase
  wt = (idx <= 6'd2) ? T_INI : (idx == 6'd5) ? T_CLR : T_CHR;  // 명령마다 필요한 시간이 다르다
 end
 else begin
  if (idx == 6'd0)       begin rs_n = 0; d_n = 8'h80; end  // 1행 첫 칸으로 이동
  else if (idx <= 6'd16) begin rs_n = 1; d_n = line1[127 - 8*(idx - 1) -: 8]; end  // 1행 16글자를 왼쪽부터
  else if (idx == 6'd17) begin rs_n = 0; d_n = 8'hC0; end  // 2행 첫 칸으로 이동
  else                   begin rs_n = 1; d_n = line2[127 - 8*(idx - 18) -: 8]; end  // 2행 16글자를 왼쪽부터
  wt = (idx == 6'd33) ? T_REST : T_CHR;     // 두 줄을 다 쓰면 20 ms 쉰다
 end
end

always @(posedge clk or posedge rst) begin
 if (rst) begin ph <= P_PWR; cnt <= 0; ini <= 1; idx <= 0; lcd_e <= 0; lcd_rs <= 0; lcd_d <= 0; end
 else case (ph)
  P_PWR: if (cnt >= T_PWR - 1) begin cnt <= 0; ph <= P_SET; end  // 전원을 켜고 50 ms 기다린다
         else cnt <= cnt + 1;
  P_SET: begin lcd_rs <= rs_n; lcd_d <= d_n; cnt <= 0; ph <= P_EH; end  // RS와 데이터를 먼저 준비한다
  P_EH:  if (cnt >= T_E) begin lcd_e <= 0; cnt <= 0; ph <= P_WAIT; end  // E를 0으로 내리면 LCD가 읽는다
         else begin lcd_e <= 1; cnt <= cnt + 1; end  // E를 1로 올린다
  P_WAIT: if (cnt >= wt - 1) begin          // LCD가 처리할 시간을 기다린다
           cnt <= 0; ph <= P_SET;
           if (ini) begin
            if (idx == 6'd5) begin ini <= 0; idx <= 0; end  // 초기화가 끝나면 글자 쓰기로
            else idx <= idx + 1;
           end
           else idx <= (idx == 6'd33) ? 6'd0 : idx + 1;  // 두 줄을 다 썼으면 처음부터 다시
          end
          else cnt <= cnt + 1;
 endcase
end

endmodule
