// Text LCD 문구: 상태·숫자 -> 16x2 문자 버퍼 (조합회로)
// 1행: 단계 이름 + 정보 + 단계 남은 시간,  2행: 전체 남은 시간 (안내·경고가 있으면 바꿈)
// 주의: 모든 문자열은 공백 포함 정확히 16글자. 짧으면 앞쪽이 0x00(사용자 정의 문자)으로 채워진다.
module lcd_fmt(state, resume_state, course, tgt, rinse_tot, rinse_done, spin_lv, spin_weak, temp_sel,
  delay_h, delay_m, rem_min, rem_sec, stg_min, stg_sec, bal_try, err_code,
  note_code, note_on, warn_code, alt2s, lvl, temp, turb, turbid, add_rinse, line1, line2);

`include "washer_defs.vh"

input [4:0] state, resume_state;
input [2:0] course, rinse_done;
input [3:0] rinse_tot;
input [1:0] spin_lv, temp_sel, bal_try, err_code;
input spin_weak, note_on, alt2s, turbid, add_rinse;
input [3:0] delay_h;
input [5:0] delay_m, rem_sec, stg_sec;
input [6:0] rem_min;
input [4:0] stg_min;
input [2:0] note_code, warn_code;
input [7:0] lvl, turb, tgt;
input [6:0] temp;
output reg [127:0] line1, line2;            // LCD 두 줄. 글자 하나가 8비트라 16글자 = 128비트

// 숫자 -> ASCII 두 글자
wire [15:0] lx = lvl * 8'd201;   // 수위 %: x*201>>9 (255 -> 100)
wire [13:0] tx = turb * 5'd25;              // CdS 값: x*25>>6 으로 0~255를 0~99로
wire [15:0] gx = tgt * 8'd201;   // 설정한 물 높이 %
wire [6:0]  rm = (rem_min > 7'd99) ? 7'd99 : rem_min;  // 두 자리까지만 보이므로 99분으로 제한
wire [11:0] b_lv, b_tp, b_tb, b_gm, b_gs, b_rm, b_rs, b_dh, b_dm, b_wt;
bin2bcd u0({1'b0, lx[15:9]}, b_lv);         // 수위
bin2bcd u1({1'b0, temp}, b_tp);             // 수온
bin2bcd u2(tx[13:6], b_tb);                 // CdS 값
bin2bcd u3({3'b000, stg_min}, b_gm);        // 단계 남은 분
bin2bcd u4({2'b00, stg_sec}, b_gs);         // 단계 남은 초
bin2bcd u5({1'b0, rm}, b_rm);               // 전체 남은 분
bin2bcd u6({2'b00, rem_sec}, b_rs);         // 전체 남은 초
bin2bcd u7({4'h0, delay_h}, b_dh);          // 예약 시간
bin2bcd u8({2'b00, delay_m}, b_dm);         // 예약 분
bin2bcd u9({1'b0, gx[15:9]}, b_wt);         // 설정한 물 높이

wire [23:0] LV = {(b_lv[11:8] != 0) ? "1" : " ", 4'h3, b_lv[7:4], 4'h3, b_lv[3:0]};   // " 70", "100"
wire [15:0] TP = {4'h3, b_tp[7:4], 4'h3, b_tp[3:0]};  // 수온 두 글자. 숫자 앞에 4'h3을 붙이면 ASCII 숫자가 된다
wire [15:0] TB = {4'h3, b_tb[7:4], 4'h3, b_tb[3:0]};  // CdS 값 두 글자
wire [39:0] STG = {4'h3, b_gm[7:4], 4'h3, b_gm[3:0], ":", 4'h3, b_gs[7:4], 4'h3, b_gs[3:0]};  // 단계 남은 시간 분:초
wire [39:0] REM = {4'h3, b_rm[7:4], 4'h3, b_rm[3:0], ":", 4'h3, b_rs[7:4], 4'h3, b_rs[3:0]};  // 전체 남은 시간 분:초
wire [15:0] DH = {4'h3, b_dh[7:4], 4'h3, b_dh[3:0]};  // 예약 시간 두 글자
wire [15:0] DM = {4'h3, b_dm[7:4], 4'h3, b_dm[3:0]};  // 예약 분 두 글자
wire [23:0] WT = (course == C_SPIN) ? " --" : {(b_wt[11:8] != 0) ? "1" : " ", 4'h3, b_wt[7:4], 4'h3, b_wt[3:0]};   // 탈수만은 물을 쓰지 않음
wire [7:0]  RN = {4'h3, 1'b0, rinse_done + 3'd1};  // 지금 몇 번째 헹굼인가
wire [7:0]  RT = {4'h3, rinse_tot};         // 전체 헹굼 횟수
wire [7:0]  SL = (spin_weak) ? "1" : {6'b001100, spin_lv};  // 탈수 세기. 쏠려서 약하게 돌면 1
wire [7:0]  BT = {6'b001100, bal_try};      // 재배치 횟수
wire [127:0] TOTAL = {"TOTAL LEFT ", REM};  // 2행의 평소 문구

reg [71:0] cname;     // 9글자
reg [23:0] ttext;     // 3글자
reg [47:0] sname;     // 6글자 (일시정지 화면의 멈춘 단계)
always @(*) begin
 case (course)                              // 코스 이름
  3'd0: cname = "STANDARD ";
  3'd1: cname = "QUICK    ";
  3'd2: cname = "WOOL     ";
  default: cname = "SPIN ONLY";
 endcase
 case (temp_sel)                            // 수온 이름
  2'd0: ttext = "CLD";
  2'd1: ttext = "30C";
  2'd2: ttext = "40C";
  default: ttext = "60C";
 endcase
 case (resume_state)                        // 일시정지 화면에 보일, 멈춘 단계 이름
  S_FILL, S_RFILL:  sname = "FILL  ";
  S_HEAT:           sname = "HEAT  ";
  S_WASH:           sname = "WASH  ";
  S_DRAIN, S_RDRAIN: sname = "DRAIN ";
  S_RINSE:          sname = "RINSE ";
  S_CHECK:          sname = "CHECK ";
  S_LOOSE:          sname = "LOOSE ";
  S_SPIN:           sname = "SPIN  ";
  S_BAL:            sname = "BAL   ";
  default:          sname = "      ";
 endcase
end

// 1행
always @(*) begin
 case (state)
  S_IDLE:   line1 = (delay_h != 0) ? {"RSV", DH, "H ", cname} : {"READY  ", cname};  // 예약이 있으면 예약 시간, 없으면 READY
  S_DELAY:  line1 = {"DELAY      ", DH, ":", DM};  // 예약 남은 시간
  S_LOCK:   line1 = "DOOR LOCK       ";     // 문 잠금
  S_FILL:   line1 = {"FILL  ", LV, "% ", STG};  // 급수: 수위와 남은 시간
  S_RFILL:  line1 = {"RFILL ", LV, "% ", STG};  // 헹굼 급수
  S_HEAT:   line1 = {"HEAT  ", TP, "C  ", STG};  // 가열: 수온과 남은 시간
  S_WASH:   line1 = {"WASH       ", STG};   // 세탁: 남은 시간
  S_DRAIN, S_RDRAIN: line1 = {"DRAIN ", LV, "% ", STG};  // 배수: 수위와 남은 시간
  S_RINSE:  line1 = {"RINSE ", RN, "/", RT, "  ", STG};  // 헹굼: 몇 번째 / 전체
  S_CHECK:  line1 = {"CHECK ", TB, "% ", (add_rinse) ? "+RINSE" : (turbid) ? "DIRTY " : "CLEAR "};  // 탁도 판정: 헹굼 추가, 탁하지만 추가 끝, 깨끗함
  S_LOOSE:  line1 = {"LOOSE ", (stg_sec >= 6'd8) ? "1" : "2", "/2  ", STG};  // 풀기: 8초씩 2회
  S_SPIN:   line1 = {"SPIN LV", SL, "   ", STG};  // 탈수: 세기와 남은 시간
  S_BAL:    line1 = {"BALANCE ", BT, "/3     "};  // 재배치 횟수
  S_STOP:   line1 = "DRUM STOPPING   ";     // 드럼 정지 대기
  S_UNLOCK: line1 = "DOOR UNLOCK     ";     // 문 잠금 해제
  S_DONE:   line1 = "FINISHED!       ";     // 완료
  S_PAUSE:  line1 = {"PAUSED    ", sname};  // 일시정지와 멈춘 단계
  S_ERR:    line1 = (err_code == E_E1) ? "E1 NO WATER IN  " :  // 오류 이름
                    (err_code == E_E2) ? "E2 NO DRAINING  " : "dE DOOR OPENED  ";
  S_CANCEL: line1 = {"CANCEL ", LV, "%     "};  // 취소: 남은 수위
  default:  line1 = "                ";
 endcase
end

// 2행: 안내(2초) > 오류 안내 번갈아 > 지속 경고 번갈아 > 평상
reg [127:0] base2, note_t, warn_t, help_t;
always @(*) begin
 case (state)
  S_IDLE:   base2 = {"W", WT, "% R", RT, " S", {6'b001100, spin_lv}, "  ", ttext};   // 예) W 70% R2 S3  40C
  S_DONE:   base2 = "OPEN THE DOOR   ";     // 완료: 문을 열라는 안내
  S_PAUSE:  base2 = "*:RESUME 0:STOP ";     // 일시정지: 이어가기와 취소 키 안내
  S_CANCEL: base2 = "DRAINING WATER  ";     // 취소: 배수 중
  default:  base2 = TOTAL;                  // 평소: 전체 남은 시간
 endcase
 case (note_code)
  N_DOOR:  note_t = "!CLOSE THE DOOR ";     // 문을 닫으세요
  N_CHILD: note_t = "!CHILD LOCK ON  ";     // 어린이 잠금 중
  N_FIX:   note_t = "!FIX CAUSE FIRST";     // 원인을 먼저 해결하세요
  N_RINSE: note_t = "!RINSE +1 ADDED ";     // 헹굼 1회 추가
  N_WATER: note_t = "!WATER IN DRUM  ";     // 드럼에 물이 있음
  default: note_t = "!KEY NOT ALLOWED";     // 쓸 수 없는 키
 endcase
 case (warn_code)
  W_FILL:  warn_t = "!WATER SLOW     ";     // 급수가 느림
  W_DRAIN: warn_t = "!DRAIN SLOW     ";     // 배수가 느림
  W_UE:    warn_t = "!UNBALANCED  UE ";     // 쏠린 채 약한 탈수
  default: warn_t = {"!REBALANCE ", BT, "/3  "};  // 재배치 중
 endcase
 case (err_code)
  E_E1:    help_t = "CHECK WATER TAP ";     // 수도 확인
  E_E2:    help_t = "CHECK DRAIN     ";     // 배수구 확인
  default: help_t = "CLOSE THE DOOR  ";     // 문 닫기
 endcase

 if (note_on) line2 = note_t;               // 1순위: 2초 안내
 else if (state == S_ERR) line2 = (alt2s) ? "#:RESUME 0:STOP " : help_t;  // 2순위: 오류 해결 방법과 키 안내를 2초마다 번갈아
 else if (warn_code != W_NONE && alt2s) line2 = warn_t;  // 3순위: 경고를 2초마다 번갈아
 else line2 = base2;                        // 4순위: 평소 문구
end

endmodule
