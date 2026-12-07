// 주 제어기: 무어 FSM(상태 레지스터 / 다음 상태 / 출력) + 설정·카운터 레지스터
// 키: 1~4 코스(표준·쾌속·울·탈수만), 5 물 높이, 6 수온, 7 헹굼, 8 탈수, 9 예약, 10 '*' 일시정지, 11 '0' 취소/초기화, 12 '#' 시작
module washer_ctrl(clk, rst, tick_1k, tick_1s, tick_m, key_hit, key_code,
  door, no_supply, clogged, unbal, child, turbid, lvl, temp, ramping,
  state, resume_state, fill_en, drain_en, heat_en, drum_mode, lock,
  course, tgt, delicate, water_sel, rinse_set, rinse_tot, rinse_done, spin_lv, spin_weak, temp_sel,
  delay_h, delay_m, rem_min, rem_sec, stg_min, stg_sec, bal_try, err_code,
  note_code, note_on, warn_code, add_rinse,
  ev_key, ev_reject, ev_start, ev_done, ev_note);

`include "washer_defs.vh"

input clk, rst, tick_1k, tick_1s, tick_m, key_hit;
input [3:0] key_code;
input door, no_supply, clogged, unbal, child, turbid, ramping;
input [7:0] lvl;
input [6:0] temp;

output reg [4:0] state;
output reg [4:0] resume_state;
output reg fill_en, drain_en, heat_en, lock;
output reg [2:0] drum_mode;
output reg [2:0] course;
output reg [7:0] tgt;
output delicate;
output reg [3:0] water_sel;   // 물 높이 / 10 (1~10 = 10~100%)
output reg [2:0] rinse_set, rinse_done;
output [3:0] rinse_tot;
output reg [1:0] spin_lv, temp_sel;
output reg spin_weak;
output reg [3:0] delay_h;
output reg [5:0] delay_m;
output reg [6:0] rem_min;
output reg [5:0] rem_sec;
output reg [4:0] stg_min;
output reg [5:0] stg_sec;
output reg [1:0] bal_try;
output reg [1:0] err_code;
output reg [2:0] note_code;
output note_on;
output reg [2:0] warn_code;
output add_rinse;
output reg ev_key, ev_reject, ev_start, ev_done, ev_note;

// 시간 기준 (기계 초 / 실제 ms)
parameter T_FILL = 300, T_DRAIN = 120;     // 시간 초과 -> E1, E2
parameter T_SLOWF = 180, T_SLOWD = 60;     // 느림 경고
parameter MS_LOCK = 500, MS_CHECK = 1000, MS_STOP = 2000, MS_BAL = 3000;

reg [4:0] next_state;
reg acc, rej;               // 키 받아들임 / 거부(또는 거부 안내)
reg [2:0] rej_note;
reg [14:0] wait_ms;
reg [15:0] phase_cnt;
reg [5:0] dly_s;
reg [1:0] extra;
reg cancel_flag, resuming;
reg [10:0] note_ms;
reg [2:0] warn_prev;

// ---------------- 코스 표 ----------------
wire [1:0] temp_def_c, spin_def_c, temp_def_n, spin_def_n;
wire [2:0] rinse_def_c, rinse_def_n;
wire [3:0] water_def_c, water_def_n;
wire [4:0] wash_m, wash_n;
wire deli_n;
wire [2:0] key_course = (key_code == 4'd2) ? C_QUICK : (key_code == 4'd3) ? C_WOOL :
                        (key_code == 4'd4) ? C_SPIN : C_STD;

course_rom u_cur(course, temp_def_c, wash_m, rinse_def_c, spin_def_c, water_def_c, delicate);
course_rom u_new(key_course, temp_def_n, wash_n, rinse_def_n, spin_def_n, water_def_n, deli_n);

// 물 높이(10% 단위) -> 목표 수위(0~255)와 급수+배수 1회 예상 분(남은 시간 추정용)
// 목표 수위는 화면 %(x*201>>9)가 정확히 10, 20, ..., 100이 되는 가장 작은 값
reg [2:0] fd_m;
always @(*) begin
 if (course == C_SPIN) begin tgt = 8'd0; fd_m = 3'd1; end
 else begin
  case (water_sel)
   4'd1: tgt = 8'd26;   4'd2: tgt = 8'd51;   4'd3: tgt = 8'd77;   4'd4: tgt = 8'd102;
   4'd5: tgt = 8'd128;  4'd6: tgt = 8'd153;  4'd7: tgt = 8'd179;  4'd8: tgt = 8'd204;
   4'd9: tgt = 8'd230;  default: tgt = 8'd255;
  endcase
  fd_m = (water_sel <= 4'd3) ? 3'd2 : (water_sel <= 4'd6) ? 3'd3 : (water_sel <= 4'd8) ? 3'd4 : 3'd5;
 end
end

reg [6:0] ttemp;     // 설정 수온
reg [2:0] heat_m;    // 가열 예상 분
reg [2:0] spin_m;    // 탈수 분
always @(*) begin
 case (temp_sel)
  2'd0: begin ttemp = 7'd0;  heat_m = 3'd0; end
  2'd1: begin ttemp = 7'd30; heat_m = 3'd2; end
  2'd2: begin ttemp = 7'd40; heat_m = 3'd3; end
  default: begin ttemp = 7'd60; heat_m = 3'd5; end
 endcase
 case (spin_lv)
  2'd0: spin_m = 3'd0;
  2'd1: spin_m = 3'd3;
  2'd2: spin_m = 3'd5;
  default: spin_m = 3'd7;
 endcase
end

// 전체 예상 시간(분) = 세탁 + 가열 + (헹굼+1)x급배수 + 헹굼x4 + 탈수
wire [6:0] rem_calc = wash_m + heat_m + (rinse_set + 3'd1) * fd_m + rinse_set * 3'd4 + spin_m;

// ---------------- 조건 ----------------
wire running   = (state >= S_FILL) && (state <= S_BAL);
wire child_blk = child && (state != S_IDLE) && (state != S_DONE);
wire kh        = key_hit && !child_blk;
wire k_pause   = (key_code == 4'd10);
wire k_cancel  = (key_code == 4'd11);
wire k_start   = (key_code == 4'd12);
wire stg_zero  = (stg_min == 0) && (stg_sec == 0);

assign rinse_tot = rinse_set + extra;
wire [4:0] after_drain = ({1'b0, rinse_done} < rinse_tot) ? S_RFILL : (spin_lv != 0) ? S_LOOSE : S_STOP;
wire last_rinse = ({1'b0, rinse_done} + 4'd1 == rinse_tot);
assign add_rinse = last_rinse && turbid && (extra != 2'd2);
wire cause_ok = (err_code == E_E1) ? !no_supply : (err_code == E_E2) ? !clogged : !door;

// ---------------- 1. 상태 레지스터 ----------------
always @(posedge clk or posedge rst) begin
 if (rst) state <= S_IDLE;
 else state <= next_state;
end

// ---------------- 2. 다음 상태 ----------------
always @(*) begin
 next_state = state;
 acc = 0; rej = 0; rej_note = N_KEY;
 if (key_hit && child_blk) begin rej = 1; rej_note = N_CHILD; end
 case (state)
  S_IDLE:
   if (kh) begin
    if (k_start) begin
     if (door) begin rej = 1; rej_note = N_DOOR; end
     else begin acc = 1; next_state = (delay_h != 0) ? S_DELAY : S_LOCK; end
    end
    else if (k_pause || (course == C_SPIN && key_code >= 4'd5 && key_code <= 4'd8)) rej = 1;   // 탈수만: 물·수온·헹굼·탈수 세기 고정
    else acc = 1;
   end
  S_DELAY:
   if (kh && k_cancel) begin acc = 1; next_state = S_IDLE; end
   else begin
    if (kh) rej = 1;
    if (delay_h == 0 && delay_m == 0 && dly_s == 0) next_state = S_LOCK;
   end
  S_LOCK:
   if (door) begin
    next_state = (resuming) ? S_ERR : S_IDLE;
    if (!resuming) begin rej = 1; rej_note = N_DOOR; end
   end
   else begin
    if (kh) rej = 1;
    if (wait_ms >= MS_LOCK) next_state = (resuming) ? resume_state : (course == C_SPIN) ? S_DRAIN : S_FILL;
   end
  S_PAUSE:
   if (door && lvl != 0) next_state = S_ERR;
   else if (kh && k_pause) begin
    if (door) begin rej = 1; rej_note = N_DOOR; end
    else begin acc = 1; next_state = (lvl != 0) ? resume_state : S_LOCK; end
   end
   else if (kh && k_cancel) begin acc = 1; next_state = (lvl != 0) ? S_CANCEL : S_IDLE; end
   else if (kh) rej = 1;
  S_ERR:
   if (kh && k_start) begin
    if (cause_ok) begin acc = 1; next_state = (err_code == E_DE) ? S_LOCK : resume_state; end
    else begin rej = 1; rej_note = N_FIX; end
   end
   else if (kh && k_cancel) begin acc = 1; next_state = S_CANCEL; end
   else if (kh) rej = 1;
  S_CANCEL:
   if (door) next_state = S_ERR;
   else begin
    if (kh) rej = 1;
    if (lvl == 0) next_state = S_STOP;
    else if (phase_cnt >= T_DRAIN) next_state = S_ERR;
   end
  S_STOP:
   if (door) next_state = S_ERR;
   else begin
    if (kh) rej = 1;
    if (wait_ms >= MS_STOP) next_state = S_UNLOCK;
   end
  S_UNLOCK: begin
    if (kh) rej = 1;
    if (wait_ms >= MS_LOCK) next_state = (cancel_flag) ? S_IDLE : S_DONE;
   end
  S_DONE:
   if (kh) begin acc = 1; next_state = S_IDLE; end
   else if (door) next_state = S_IDLE;
  default:   // 동작 상태 S_FILL ~ S_BAL: 공통 예외 먼저
   if (door) next_state = S_ERR;
   else if (kh && k_pause) begin acc = 1; next_state = S_PAUSE; end
   else if (kh && k_cancel) begin acc = 1; next_state = S_CANCEL; end
   else begin
    if (kh) rej = 1;
    case (state)
     S_FILL:  if (phase_cnt >= T_FILL) next_state = S_ERR;
              else if (lvl >= tgt) next_state = (temp_sel != 0) ? S_HEAT : S_WASH;
     S_HEAT:  if (temp >= ttemp) next_state = S_WASH;
     S_WASH:  if (stg_zero) next_state = S_DRAIN;
     S_DRAIN, S_RDRAIN:
              if (lvl == 0) next_state = after_drain;
              else if (phase_cnt >= T_DRAIN) next_state = S_ERR;
     S_RFILL: if (phase_cnt >= T_FILL) next_state = S_ERR;
              else if (lvl >= tgt) next_state = S_RINSE;
     S_RINSE: if (stg_zero) next_state = S_CHECK;
     S_CHECK: if (wait_ms >= MS_CHECK) next_state = S_RDRAIN;
     S_LOOSE: if (stg_zero) next_state = S_SPIN;
     S_SPIN:  if (ramping && unbal && !spin_weak && bal_try != 2'd3) next_state = S_BAL;
              else if (stg_zero) next_state = S_STOP;
     S_BAL:   if (wait_ms >= MS_BAL) next_state = S_SPIN;
     default: next_state = S_IDLE;
    endcase
   end
 endcase
end

// ---------------- 3. 무어 출력 ----------------
always @(*) begin
 fill_en = 0; drain_en = 0; heat_en = 0; drum_mode = D_STOP; lock = 0;
 case (state)
  S_LOCK:   lock = 1;
  S_FILL:   begin fill_en = 1; lock = 1; end
  S_HEAT:   begin heat_en = 1; lock = 1; end
  S_WASH:   begin drum_mode = (delicate) ? D_DELI : D_WASH; lock = 1; end
  S_DRAIN:  begin drain_en = 1; lock = 1; end
  S_RFILL:  begin fill_en = 1; lock = 1; end
  S_RINSE:  begin drum_mode = (delicate) ? D_DELI : D_WASH; lock = 1; end
  S_CHECK:  lock = 1;
  S_RDRAIN: begin drain_en = 1; lock = 1; end
  S_LOOSE:  begin drain_en = 1; drum_mode = D_LOOSE; lock = 1; end
  S_SPIN:   begin drain_en = 1; drum_mode = D_SPIN; lock = 1; end
  S_BAL:    begin drain_en = 1; drum_mode = D_BAL; lock = 1; end
  S_STOP:   lock = 1;
  S_PAUSE:  lock = (lvl != 0);   // 물이 남아 있으면 잠금 유지
  S_ERR:    lock = 1;
  S_CANCEL: begin drain_en = 1; lock = 1; end
  default:  lock = 0;
 endcase
end

// ---------------- 데이터경로 ----------------
wire enter_new  = (next_state != state);
wire from_pause = (state == S_PAUSE) || (state == S_LOCK && resuming);
wire proc_next  = ((next_state >= S_FILL) && (next_state <= S_SPIN)) || (next_state == S_CANCEL);
wire cnt_on     = running || (state == S_CANCEL);
wire start_go   = (state == S_IDLE) && ((next_state == S_LOCK) || (next_state == S_DELAY));
wire chk_end    = (state == S_CHECK) && (next_state == S_RDRAIN);

// 실제 ms 대기: 상태가 바뀔 때마다 0
always @(posedge clk or posedge rst) begin
 if (rst) wait_ms <= 0;
 else if (enter_new) wait_ms <= 0;
 else if (tick_1k && wait_ms != 15'h7fff) wait_ms <= wait_ms + 1;
end

// 기계 초 단계 카운터: 새 동작 상태에 들어갈 때만 0 (일시정지·재잠금 복귀는 이어서)
always @(posedge clk or posedge rst) begin
 if (rst) phase_cnt <= 0;
 else if (enter_new && proc_next && !from_pause) phase_cnt <= 0;
 else if (cnt_on && tick_m && phase_cnt != 16'hffff) phase_cnt <= phase_cnt + 1;
end

// 설정 레지스터(대기 상태에서 키로 바꾼다) + 예약 카운트다운
always @(posedge clk or posedge rst) begin
 if (rst) begin
  course <= C_STD; water_sel <= 4'd7; rinse_set <= 3'd2; spin_lv <= 2'd3; temp_sel <= 2'd2;
  delay_h <= 0; delay_m <= 0; dly_s <= 0;
 end
 else if (state == S_IDLE && acc) begin
  case (key_code)
   4'd1, 4'd2, 4'd3, 4'd4, 4'd11: begin
    course <= key_course; water_sel <= water_def_n; rinse_set <= rinse_def_n; spin_lv <= spin_def_n; temp_sel <= temp_def_n;
    if (key_code == 4'd11) delay_h <= 0;
   end
   4'd5:  water_sel <= (water_sel >= 4'd10) ? 4'd1 : water_sel + 4'd1;   // 10 -> 20 -> ... -> 100 -> 10%
   4'd6:  temp_sel <= temp_sel + 2'd1;
   4'd7:  rinse_set <= (rinse_set >= 3'd5) ? 3'd1 : rinse_set + 3'd1;
   4'd8:  spin_lv <= spin_lv + 2'd1;
   4'd9:  delay_h <= (delay_h >= 4'd12) ? 4'd0 : delay_h + 4'd1;
   4'd12: begin delay_m <= 0; dly_s <= 0; end
   default: ;
  endcase
 end
 else if (state == S_DELAY && tick_m) begin
  if (dly_s != 0) dly_s <= dly_s - 1;
  else if (delay_m != 0) begin delay_m <= delay_m - 1; dly_s <= 6'd59; end
  else if (delay_h != 0) begin delay_h <= delay_h - 1; delay_m <= 6'd59; dly_s <= 6'd59; end
 end
end

// 한 번의 세탁 동안 쓰는 레지스터
always @(posedge clk or posedge rst) begin
 if (rst) begin
  rinse_done <= 0; extra <= 0; bal_try <= 0; spin_weak <= 0;
  cancel_flag <= 0; resuming <= 0; resume_state <= S_IDLE; err_code <= E_NONE;
 end
 else begin
  if (start_go || next_state == S_IDLE) begin
   rinse_done <= 0; extra <= 0; bal_try <= 0; spin_weak <= 0; cancel_flag <= 0; resuming <= 0;
  end
  else begin
   if (chk_end) begin
    rinse_done <= rinse_done + 3'd1;
    if (add_rinse) extra <= extra + 2'd1;
   end
   if (state == S_SPIN && next_state == S_BAL) bal_try <= bal_try + 2'd1;
   if (state == S_SPIN && ramping && unbal && !spin_weak && bal_try == 2'd3) spin_weak <= 1;
   if (next_state == S_CANCEL) cancel_flag <= 1;
   if ((state == S_PAUSE || state == S_ERR) && next_state == S_LOCK) resuming <= 1;
   else if (state == S_LOCK && enter_new) resuming <= 0;
  end
  // 복귀할 상태: 일시정지에서 왔거나 재잠금 중이면 그대로 둔다
  if (next_state == S_PAUSE && state != S_PAUSE) resume_state <= state;
  else if (next_state == S_ERR && state != S_ERR && state != S_PAUSE && state != S_LOCK) resume_state <= state;
  if (next_state == S_ERR && state != S_ERR)
   err_code <= (door) ? E_DE : (state == S_FILL || state == S_RFILL) ? E_E1 : E_E2;
  else if (state == S_ERR && enter_new) err_code <= E_NONE;
 end
end

// 단계 남은 시간: 들어갈 때 예상값을 넣고 1초씩 줄인다
wire lvl_next = (next_state == S_FILL) || (next_state == S_RFILL) || (next_state == S_DRAIN) ||
                (next_state == S_RDRAIN) || (next_state == S_CANCEL) || (next_state == S_HEAT);
wire tim_next = (next_state == S_WASH) || (next_state == S_RINSE) || (next_state == S_LOOSE) || (next_state == S_SPIN);
wire stg_load = enter_new && (lvl_next || (tim_next && !from_pause && state != S_BAL));
wire stg_run  = (state == S_FILL) || (state == S_RFILL) || (state == S_HEAT) || (state == S_WASH) ||
                (state == S_DRAIN) || (state == S_RDRAIN) || (state == S_RINSE) || (state == S_LOOSE) ||
                (state == S_SPIN) || (state == S_CANCEL);
wire stg_tick = (state == S_LOOSE) ? tick_1s : tick_m;   // 풀기는 실제 시간

// 전체 남은 시간(분·초를 따로 세서 나눗셈을 피한다)
// 판정·풀기·재배치는 실제 시간으로 도는 단계라 실제 1초마다 줄인다(배속 때 한꺼번에 줄지 않게)
wire real_st  = (state == S_CHECK) || (state == S_LOOSE) || (state == S_BAL);
wire rem_tick = (real_st) ? tick_1s : tick_m;
always @(posedge clk or posedge rst) begin
 if (rst) begin rem_min <= 0; rem_sec <= 0; end
 else if (start_go) begin rem_min <= rem_calc; rem_sec <= 0; end
 else if (next_state == S_DONE) begin rem_min <= 0; rem_sec <= 0; end
 else if (chk_end && add_rinse) rem_min <= rem_min + fd_m + 7'd4;
 else if (stg_load && next_state == S_SPIN) begin rem_min <= {4'd0, spin_m}; rem_sec <= 0; end  // 마지막 단계: 탈수 시간으로 보정
 else if (running && rem_tick) begin
  if (rem_sec != 0) rem_sec <= rem_sec - 1;
  else if (rem_min != 0) begin rem_min <= rem_min - 1; rem_sec <= 6'd59; end
 end
end

// (단계 남은 시간 레지스터는 아래)
wire [15:0] drain_x = lvl * 8'd85;                        // 수위/3 근사 (x*85>>8)
wire [6:0]  dtemp   = (ttemp > temp) ? ttemp - temp : 7'd0;
wire [9:0]  heat_s  = dtemp * 3'd6;
reg  [8:0]  ld_s;
reg  [4:0]  ld_m;
reg         ld_by_s;
always @(*) begin
 ld_s = 0; ld_m = 0; ld_by_s = 1;
 case (next_state)
  S_FILL, S_RFILL:             ld_s = (lvl < tgt) ? {1'b0, tgt - lvl} : 9'd0;
  S_DRAIN, S_RDRAIN, S_CANCEL: ld_s = {1'b0, drain_x[15:8]};
  S_HEAT:                      ld_s = heat_s[8:0];
  S_LOOSE:                     ld_s = 9'd16;
  S_WASH:  begin ld_by_s = 0; ld_m = wash_m; end
  S_RINSE: begin ld_by_s = 0; ld_m = 5'd4; end
  S_SPIN:  begin ld_by_s = 0; ld_m = {2'b00, spin_m}; end
  default: ;
 endcase
end
// 초 -> 분:초 (최대 299초, 비교 4번)
wire [2:0] ld_sm = (ld_s >= 9'd240) ? 3'd4 : (ld_s >= 9'd180) ? 3'd3 :
                   (ld_s >= 9'd120) ? 3'd2 : (ld_s >= 9'd60)  ? 3'd1 : 3'd0;
wire [8:0] ld_ss = ld_s - ld_sm * 6'd60;

always @(posedge clk or posedge rst) begin
 if (rst) begin stg_min <= 0; stg_sec <= 0; end
 else if (stg_load) begin
  if (ld_by_s) begin stg_min <= {2'b00, ld_sm}; stg_sec <= ld_ss[5:0]; end
  else begin stg_min <= ld_m; stg_sec <= 0; end
 end
 else if (stg_run && stg_tick) begin
  if (stg_sec != 0) stg_sec <= stg_sec - 1;
  else if (stg_min != 0) begin stg_min <= stg_min - 1; stg_sec <= 6'd59; end
 end
end

// 지속 경고(조합회로)
always @(*) begin
 if (state == S_BAL) warn_code = W_BAL;
 else if ((state == S_FILL || state == S_RFILL) && phase_cnt >= T_SLOWF) warn_code = W_FILL;
 else if ((state == S_DRAIN || state == S_RDRAIN) && phase_cnt >= T_SLOWD) warn_code = W_DRAIN;
 else if (spin_weak && state == S_SPIN) warn_code = W_UE;
 else warn_code = W_NONE;
end

// 일시 안내 2초
assign note_on = (note_ms != 0);
always @(posedge clk or posedge rst) begin
 if (rst) begin note_code <= N_NONE; note_ms <= 0; end
 else if (rej) begin note_code <= rej_note; note_ms <= 11'd2000; end
 else if (chk_end && add_rinse) begin note_code <= N_RINSE; note_ms <= 11'd2000; end
 else if (state != S_PAUSE && next_state == S_PAUSE && lvl != 0) begin note_code <= N_WATER; note_ms <= 11'd2000; end
 else if (state == S_ERR && enter_new) note_ms <= 0;        // 오류에서 벗어나면 남은 안내를 지운다
 else if (tick_1k && note_ms != 0) note_ms <= note_ms - 1;
end

// 소리 이벤트(1클럭 펄스)
always @(posedge clk or posedge rst) begin
 if (rst) begin
  ev_key <= 0; ev_reject <= 0; ev_start <= 0; ev_done <= 0; ev_note <= 0; warn_prev <= W_NONE;
 end
 else begin
  warn_prev <= warn_code;
  ev_key    <= acc;
  ev_reject <= rej;
  ev_start  <= start_go;
  ev_done   <= (next_state == S_DONE) && (state != S_DONE);
  ev_note   <= (chk_end && add_rinse) || (warn_code != W_NONE && warn_prev == W_NONE);
 end
end

endmodule
