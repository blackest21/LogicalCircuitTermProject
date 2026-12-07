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
output reg [127:0] line1, line2;

// 숫자 -> ASCII 두 글자
wire [15:0] lx = lvl * 8'd201;   // 수위 %: x*201>>9 (255 -> 100)
wire [13:0] tx = turb * 5'd25;
wire [15:0] gx = tgt * 8'd201;   // 설정한 물 높이 %
wire [6:0]  rm = (rem_min > 7'd99) ? 7'd99 : rem_min;
wire [11:0] b_lv, b_tp, b_tb, b_gm, b_gs, b_rm, b_rs, b_dh, b_dm, b_wt;
bin2bcd u0({1'b0, lx[15:9]}, b_lv);
bin2bcd u1({1'b0, temp}, b_tp);
bin2bcd u2(tx[13:6], b_tb);
bin2bcd u3({3'b000, stg_min}, b_gm);
bin2bcd u4({2'b00, stg_sec}, b_gs);
bin2bcd u5({1'b0, rm}, b_rm);
bin2bcd u6({2'b00, rem_sec}, b_rs);
bin2bcd u7({4'h0, delay_h}, b_dh);
bin2bcd u8({2'b00, delay_m}, b_dm);
bin2bcd u9({1'b0, gx[15:9]}, b_wt);

wire [23:0] LV = {(b_lv[11:8] != 0) ? "1" : " ", 4'h3, b_lv[7:4], 4'h3, b_lv[3:0]};   // " 70", "100"
wire [15:0] TP = {4'h3, b_tp[7:4], 4'h3, b_tp[3:0]};
wire [15:0] TB = {4'h3, b_tb[7:4], 4'h3, b_tb[3:0]};
wire [39:0] STG = {4'h3, b_gm[7:4], 4'h3, b_gm[3:0], ":", 4'h3, b_gs[7:4], 4'h3, b_gs[3:0]};
wire [39:0] REM = {4'h3, b_rm[7:4], 4'h3, b_rm[3:0], ":", 4'h3, b_rs[7:4], 4'h3, b_rs[3:0]};
wire [15:0] DH = {4'h3, b_dh[7:4], 4'h3, b_dh[3:0]};
wire [15:0] DM = {4'h3, b_dm[7:4], 4'h3, b_dm[3:0]};
wire [23:0] WT = (course == C_SPIN) ? " --" : {(b_wt[11:8] != 0) ? "1" : " ", 4'h3, b_wt[7:4], 4'h3, b_wt[3:0]};   // 탈수만은 물을 쓰지 않음
wire [7:0]  RN = {4'h3, 1'b0, rinse_done + 3'd1};
wire [7:0]  RT = {4'h3, rinse_tot};
wire [7:0]  SL = (spin_weak) ? "1" : {6'b001100, spin_lv};
wire [7:0]  BT = {6'b001100, bal_try};
wire [127:0] TOTAL = {"TOTAL LEFT ", REM};

reg [71:0] cname;     // 9글자
reg [23:0] ttext;     // 3글자
reg [47:0] sname;     // 6글자 (일시정지 화면의 멈춘 단계)
always @(*) begin
 case (course)
  3'd0: cname = "STANDARD ";
  3'd1: cname = "QUICK    ";
  3'd2: cname = "WOOL     ";
  default: cname = "SPIN ONLY";
 endcase
 case (temp_sel)
  2'd0: ttext = "CLD";
  2'd1: ttext = "30C";
  2'd2: ttext = "40C";
  default: ttext = "60C";
 endcase
 case (resume_state)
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
  S_IDLE:   line1 = (delay_h != 0) ? {"RSV", DH, "H ", cname} : {"READY  ", cname};
  S_DELAY:  line1 = {"DELAY      ", DH, ":", DM};
  S_LOCK:   line1 = "DOOR LOCK       ";
  S_FILL:   line1 = {"FILL  ", LV, "% ", STG};
  S_RFILL:  line1 = {"RFILL ", LV, "% ", STG};
  S_HEAT:   line1 = {"HEAT  ", TP, "C  ", STG};
  S_WASH:   line1 = {"WASH       ", STG};
  S_DRAIN, S_RDRAIN: line1 = {"DRAIN ", LV, "% ", STG};
  S_RINSE:  line1 = {"RINSE ", RN, "/", RT, "  ", STG};
  S_CHECK:  line1 = {"CHECK ", TB, "% ", (add_rinse) ? "+RINSE" : (turbid) ? "DIRTY " : "CLEAR "};
  S_LOOSE:  line1 = {"LOOSE ", (stg_sec >= 6'd8) ? "1" : "2", "/2  ", STG};
  S_SPIN:   line1 = {"SPIN LV", SL, "   ", STG};
  S_BAL:    line1 = {"BALANCE ", BT, "/3     "};
  S_STOP:   line1 = "DRUM STOPPING   ";
  S_UNLOCK: line1 = "DOOR UNLOCK     ";
  S_DONE:   line1 = "FINISHED!       ";
  S_PAUSE:  line1 = {"PAUSED    ", sname};
  S_ERR:    line1 = (err_code == E_E1) ? "E1 NO WATER IN  " :
                    (err_code == E_E2) ? "E2 NO DRAINING  " : "dE DOOR OPENED  ";
  S_CANCEL: line1 = {"CANCEL ", LV, "%     "};
  default:  line1 = "                ";
 endcase
end

// 2행: 안내(2초) > 오류 안내 번갈아 > 지속 경고 번갈아 > 평상
reg [127:0] base2, note_t, warn_t, help_t;
always @(*) begin
 case (state)
  S_IDLE:   base2 = {"W", WT, "% R", RT, " S", {6'b001100, spin_lv}, "  ", ttext};   // 예) W 70% R2 S3  40C
  S_DONE:   base2 = "OPEN THE DOOR   ";
  S_PAUSE:  base2 = "*:RESUME 0:STOP ";
  S_CANCEL: base2 = "DRAINING WATER  ";
  default:  base2 = TOTAL;
 endcase
 case (note_code)
  N_DOOR:  note_t = "!CLOSE THE DOOR ";
  N_CHILD: note_t = "!CHILD LOCK ON  ";
  N_FIX:   note_t = "!FIX CAUSE FIRST";
  N_RINSE: note_t = "!RINSE +1 ADDED ";
  N_WATER: note_t = "!WATER IN DRUM  ";
  default: note_t = "!KEY NOT ALLOWED";
 endcase
 case (warn_code)
  W_FILL:  warn_t = "!WATER SLOW     ";
  W_DRAIN: warn_t = "!DRAIN SLOW     ";
  W_UE:    warn_t = "!UNBALANCED  UE ";
  default: warn_t = {"!REBALANCE ", BT, "/3  "};
 endcase
 case (err_code)
  E_E1:    help_t = "CHECK WATER TAP ";
  E_E2:    help_t = "CHECK DRAIN     ";
  default: help_t = "CLOSE THE DOOR  ";
 endcase

 if (note_on) line2 = note_t;
 else if (state == S_ERR) line2 = (alt2s) ? "#:RESUME 0:STOP " : help_t;
 else if (warn_code != W_NONE && alt2s) line2 = warn_t;
 else line2 = base2;
end

endmodule
