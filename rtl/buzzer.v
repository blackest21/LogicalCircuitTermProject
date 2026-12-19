// Piezo: 이벤트별 음 시퀀스를 ROM(case 표)에서 차례로 읽는다
// 우선순위: 오류(alarm) > 완료 > 시작 > 거부 > 알림 > 키
// 단, 오류 경보 중의 거부(원인을 안 고치고 # 등)는 경보에 잠깐 끼어들고, 끝나면 경보가 다시 울린다.
module buzzer(clk, rst, tick_1k, ev_key, ev_reject, ev_start, ev_done, ev_note, alarm, piezo);
input clk, rst, tick_1k, ev_key, ev_reject, ev_start, ev_done, ev_note, alarm;
output reg piezo;

parameter CLK_HZ = 1000000;
// 반주기 클럭 수 = CLK_HZ / (2 x f)
localparam H_REST = 0,                      // 쉼표: 소리 없음
           H_G4 = CLK_HZ / 784,  H_C5 = CLK_HZ / 1046, H_E5 = CLK_HZ / 1318,  // 음마다 반주기 클럭 수: 솔, 도, 미
           H_G5 = CLK_HZ / 1568, H_A5 = CLK_HZ / 1760, H_C6 = CLK_HZ / 2094,  // 솔, 라, 높은 도
           H_K  = CLK_HZ / 4000;          // 키음 2 kHz

// 시퀀스 시작 주소와 우선순위
localparam A_KEY = 5'd0, A_NOTE = 5'd1, A_REJ = 5'd4, A_START = 5'd5, A_DONE = 5'd8, A_ALARM = 5'd16;  // 소리마다 ROM에서 시작하는 위치
localparam PR_KEY = 3'd1, PR_NOTE = 3'd2, PR_REJ = 3'd3, PR_START = 3'd4, PR_DONE = 3'd5, PR_ALARM = 3'd6,  // 숫자가 클수록 먼저 울린다
           PR_REJA = 3'd7;   // 경보 중 거부음

reg [4:0]  idx;                             // 지금 읽는 ROM 위치
reg [2:0]  pri;          // 0이면 쉬는 중
reg [9:0]  ms;                              // 지금 음이 울린 시간
reg [19:0] tc;                              // 반주기 카운터
reg [19:0] hp;                              // 지금 음의 반주기
reg [9:0]  dur;                             // 지금 음의 길이(ms)
reg        last;                            // 마지막 음인가

// ROM: (반주기, 길이 ms, 마지막 음)
always @(*) begin
 case (idx)
  5'd0:  begin hp = H_K;    dur = 10'd40;  last = 1; end   // 키
  5'd1:  begin hp = H_A5;   dur = 10'd80;  last = 0; end   // 알림 두 번
  5'd2:  begin hp = H_REST; dur = 10'd60;  last = 0; end
  5'd3:  begin hp = H_A5;   dur = 10'd80;  last = 1; end
  5'd4:  begin hp = H_G4;   dur = 10'd150; last = 1; end   // 거부
  5'd5:  begin hp = H_C5;   dur = 10'd100; last = 0; end   // 시작
  5'd6:  begin hp = H_E5;   dur = 10'd100; last = 0; end
  5'd7:  begin hp = H_G5;   dur = 10'd150; last = 1; end
  5'd8:  begin hp = H_G5;   dur = 10'd200; last = 0; end   // 완료 8음(직접 만든 멜로디)
  5'd9:  begin hp = H_E5;   dur = 10'd200; last = 0; end
  5'd10: begin hp = H_C5;   dur = 10'd200; last = 0; end
  5'd11: begin hp = H_E5;   dur = 10'd200; last = 0; end
  5'd12: begin hp = H_G5;   dur = 10'd200; last = 0; end
  5'd13: begin hp = H_C6;   dur = 10'd200; last = 0; end
  5'd14: begin hp = H_G5;   dur = 10'd200; last = 0; end
  5'd15: begin hp = H_C6;   dur = 10'd400; last = 1; end
  5'd16: begin hp = H_A5;   dur = 10'd300; last = 0; end   // 오류 경보(반복)
  5'd17: begin hp = H_E5;   dur = 10'd300; last = 1; end
  default: begin hp = H_REST; dur = 10'd1; last = 1; end
 endcase
end

// 이번 클럭에 들어온 이벤트 중 가장 높은 것
reg [2:0] npri;
reg [4:0] naddr;
always @(*) begin
 if (alarm && ev_reject) begin npri = PR_REJA; naddr = A_REJ; end  // 오류 경보 중의 거부음
 else if (alarm)     begin npri = PR_ALARM; naddr = A_ALARM; end  // 오류 경보
 else if (ev_done)   begin npri = PR_DONE;  naddr = A_DONE;  end  // 완료 멜로디
 else if (ev_start)  begin npri = PR_START; naddr = A_START; end  // 시작음
 else if (ev_reject) begin npri = PR_REJ;   naddr = A_REJ;   end  // 거부음
 else if (ev_note)   begin npri = PR_NOTE;  naddr = A_NOTE;  end  // 알림음
 else if (ev_key)    begin npri = PR_KEY;   naddr = A_KEY;   end  // 키음
 else                begin npri = 3'd0;     naddr = A_KEY;   end  // 새 소리 없음
end

// 더 높은 이벤트만 끼어든다(경보는 끝나면 다시 시작). 경보가 막 풀린 순간의 이벤트(재개·취소 키음)는 바로 받는다
wire take = (npri != 0) && ((npri > pri) || (pri == PR_ALARM && !alarm));  // 더 중요한 소리면 지금 소리를 끊고 시작한다

always @(posedge clk or posedge rst) begin
 if (rst) begin idx <= 0; pri <= 0; ms <= 0; end
 else if (take) begin idx <= naddr; pri <= npri; ms <= 0; end  // 새 소리의 첫 음으로
 else if (pri == PR_ALARM && !alarm) pri <= 0;            // 오류가 풀리면 바로 멈춤
 else if (pri != 0 && tick_1k) begin
  if (ms >= dur - 1) begin                  // 음 길이가 끝나면
   ms <= 0;
   if (last) pri <= 0;                      // 마지막 음이면 멈춘다
   else idx <= idx + 1;                     // 다음 음으로
  end
  else ms <= ms + 1;
 end
end

// 음 발생: 반주기마다 반전
always @(posedge clk or posedge rst) begin
 if (rst) begin tc <= 0; piezo <= 0; end
 else if (pri == 0 || hp == 0) begin tc <= 0; piezo <= 0; end  // 소리가 없으면 0
 else if (tc >= hp - 1) begin tc <= 0; piezo <= ~piezo; end  // 반주기마다 뒤집어 소리를 낸다
 else tc <= tc + 1;
end

endmodule
