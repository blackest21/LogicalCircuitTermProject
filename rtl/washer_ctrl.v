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

output reg [4:0] state;                     // 지금 상태 번호(0~19)
output reg [4:0] resume_state;              // 멈추기 직전의 상태. 이어갈 때 여기로 돌아간다
output reg fill_en, drain_en, heat_en, lock;  // 급수, 배수, 가열, 문 잠금 명령(1 = 켬)
output reg [2:0] drum_mode;                 // 드럼 동작 종류(D_STOP, D_WASH, D_SPIN 등)
output reg [2:0] course;                    // 고른 코스
output reg [7:0] tgt;                       // 목표 수위(0~255)
output delicate;                            // 1이면 울·섬세 드럼 패턴
output reg [3:0] water_sel;   // 물 높이 / 10 (1~10 = 10~100%)
output reg [2:0] rinse_set, rinse_done;     // 설정한 헹굼 횟수, 끝낸 헹굼 횟수
output [3:0] rinse_tot;                     // 전체 헹굼 횟수 = 설정 + 추가
output reg [1:0] spin_lv, temp_sel;         // 탈수 세기(0~3), 수온 선택(0~3)
output reg spin_weak;                       // 쏠림이 안 풀려 약하게 탈수하는 중
output reg [3:0] delay_h;                   // 예약 남은 시간
output reg [5:0] delay_m;                   // 예약 남은 분
output reg [6:0] rem_min;                   // 전체 남은 분
output reg [5:0] rem_sec;                   // 전체 남은 초
output reg [4:0] stg_min;                   // 지금 단계의 남은 분
output reg [5:0] stg_sec;                   // 지금 단계의 남은 초
output reg [1:0] bal_try;                   // 재배치한 횟수(최대 3)
output reg [1:0] err_code;                  // 오류 종류(E1 급수, E2 배수, dE 문 열림)
output reg [2:0] note_code;                 // 2초 안내 문구 번호
output note_on;                             // 안내 문구를 보이는 중
output reg [2:0] warn_code;                 // 경고 번호(느린 급수·배수, 쏠림)
output add_rinse;                           // 이번 판정에서 헹굼을 추가한다
output reg ev_key, ev_reject, ev_start, ev_done, ev_note;  // 버저로 보내는 1클럭 신호: 키, 거부, 시작, 완료, 알림

// 시간 기준 (기계 초 / 실제 ms)
parameter T_FILL = 300, T_DRAIN = 120;     // 시간 초과 -> E1, E2
parameter T_SLOWF = 180, T_SLOWD = 60;     // 느림 경고
parameter MS_LOCK = 500, MS_CHECK = 1000, MS_STOP = 2000, MS_BAL = 3000;  // 실제 ms: 잠금 0.5초, 탁도 판정 1초, 정지 대기 2초, 재배치 3초

reg [4:0] next_state;                       // 다음 클럭에 갈 상태
reg acc, rej;               // 키 받아들임 / 거부(또는 거부 안내)
reg [2:0] rej_note;                         // 거부할 때 보일 안내 번호
reg [14:0] wait_ms;                         // 지금 상태에 머문 실제 시간(ms)
reg [15:0] phase_cnt;                       // 지금 단계에 머문 기계 시간(초). 시간 초과 판정용
reg [5:0] dly_s;                            // 예약 카운트다운의 초
reg [1:0] extra;                            // 탁해서 추가한 헹굼 횟수(최대 2)
reg cancel_flag, resuming;                  // 취소 중인지, 다시 잠근 뒤 이어갈 것인지
reg [10:0] note_ms;                         // 안내 문구가 남은 시간(ms)
reg [2:0] warn_prev;                        // 한 클럭 전 경고. 경고가 새로 생긴 순간을 찾는 데 쓴다

// ---------------- 코스 표 ----------------
wire [1:0] temp_def_c, spin_def_c, temp_def_n, spin_def_n;  // 끝이 _c: 지금 코스의 값, _n: 방금 누른 키의 코스 값
wire [2:0] rinse_def_c, rinse_def_n;
wire [3:0] water_def_c, water_def_n;
wire [4:0] wash_m, wash_n;
wire deli_n;
wire [2:0] key_course = (key_code == 4'd2) ? C_QUICK : (key_code == 4'd3) ? C_WOOL :  // 누른 키를 코스 번호로 바꾼다
                        (key_code == 4'd4) ? C_SPIN : C_STD;  // 1번과 0번은 표준 코스

course_rom u_cur(course, temp_def_c, wash_m, rinse_def_c, spin_def_c, water_def_c, delicate);  // 지금 코스의 세탁 시간, 섬세 여부를 얻는다
course_rom u_new(key_course, temp_def_n, wash_n, rinse_def_n, spin_def_n, water_def_n, deli_n);  // 방금 누른 키의 코스 기본값을 얻는다

// 물 높이(10% 단위) -> 목표 수위(0~255)와 급수+배수 1회 예상 분(남은 시간 추정용)
// 목표 수위는 화면 %(x*201>>9)가 정확히 10, 20, ..., 100이 되는 가장 작은 값
reg [2:0] fd_m;                             // 급수와 배수 1회에 걸리는 예상 분
always @(*) begin
 if (course == C_SPIN) begin tgt = 8'd0; fd_m = 3'd1; end  // 탈수만 코스는 물을 쓰지 않는다
 else begin
  case (water_sel)
   4'd1: tgt = 8'd26;   4'd2: tgt = 8'd51;   4'd3: tgt = 8'd77;   4'd4: tgt = 8'd102;  // 10, 20, 30, 40%
   4'd5: tgt = 8'd128;  4'd6: tgt = 8'd153;  4'd7: tgt = 8'd179;  4'd8: tgt = 8'd204;  // 50, 60, 70, 80%
   4'd9: tgt = 8'd230;  default: tgt = 8'd255;  // 90, 100%
  endcase
  fd_m = (water_sel <= 4'd3) ? 3'd2 : (water_sel <= 4'd6) ? 3'd3 : (water_sel <= 4'd8) ? 3'd4 : 3'd5;  // 물이 많을수록 급수와 배수가 오래 걸린다
 end
end

reg [6:0] ttemp;     // 설정 수온
reg [2:0] heat_m;    // 가열 예상 분
reg [2:0] spin_m;    // 탈수 분
always @(*) begin
 case (temp_sel)
  2'd0: begin ttemp = 7'd0;  heat_m = 3'd0; end  // 냉수: 가열 없음
  2'd1: begin ttemp = 7'd30; heat_m = 3'd2; end  // 30도
  2'd2: begin ttemp = 7'd40; heat_m = 3'd3; end  // 40도
  default: begin ttemp = 7'd60; heat_m = 3'd5; end  // 60도
 endcase
 case (spin_lv)
  2'd0: spin_m = 3'd0;                      // 탈수 없음
  2'd1: spin_m = 3'd3;                      // 약: 3분
  2'd2: spin_m = 3'd5;                      // 중: 5분
  default: spin_m = 3'd7;                   // 강: 7분
 endcase
end

// 전체 예상 시간(분) = 세탁 + 가열 + (헹굼+1)x급배수 + 헹굼x4 + 탈수
wire [6:0] rem_calc = wash_m + heat_m + (rinse_set + 3'd1) * fd_m + rinse_set * 3'd4 + spin_m;  // 표준 코스: 12 + 3 + 3x4 + 2x4 + 7 = 42분

// ---------------- 조건 ----------------
wire running   = (state >= S_FILL) && (state <= S_BAL);  // 진행 중인 상태인가(급수 ~ 재배치)
wire child_blk = child && (state != S_IDLE) && (state != S_DONE);  // 어린이 잠금으로 키를 막는가. 대기와 완료에서는 막지 않는다
wire kh        = key_hit && !child_blk;     // 받아도 되는 키가 눌렸다
wire k_pause   = (key_code == 4'd10);       // * 키
wire k_cancel  = (key_code == 4'd11);       // 0 키
wire k_start   = (key_code == 4'd12);       // # 키
wire stg_zero  = (stg_min == 0) && (stg_sec == 0);  // 단계 남은 시간이 0이 됐다

assign rinse_tot = rinse_set + extra;       // 사용자가 고른 rinse_set은 그대로 두고 extra만 더한다
wire [4:0] after_drain = ({1'b0, rinse_done} < rinse_tot) ? S_RFILL : (spin_lv != 0) ? S_LOOSE : S_STOP;  // 배수 뒤 갈 곳: 헹굼이 남았으면 헹굼 급수, 탈수가 있으면 풀기, 없으면 정지
wire last_rinse = ({1'b0, rinse_done} + 4'd1 == rinse_tot);  // 이번이 마지막 헹굼인가
assign add_rinse = last_rinse && turbid && (extra != 2'd2);  // 마지막 헹굼 + 물이 탁함 + 아직 2회를 추가하지 않음
wire cause_ok = (err_code == E_E1) ? !no_supply : (err_code == E_E2) ? !clogged : !door;  // 오류 원인(수도, 배수구, 문)이 해결됐는가

// ---------------- 1. 상태 레지스터 ----------------
always @(posedge clk or posedge rst) begin
 if (rst) state <= S_IDLE;                  // 리셋하면 대기 상태
 else state <= next_state;                  // 클럭마다 다음 상태로 바뀐다
end

// ---------------- 2. 다음 상태 ----------------
always @(*) begin
 next_state = state;                        // 기본값: 갈 곳이 없으면 지금 상태에 머문다
 acc = 0; rej = 0; rej_note = N_KEY;        // 기본값을 먼저 정해 래치가 생기지 않게 한다
 if (key_hit && child_blk) begin rej = 1; rej_note = N_CHILD; end  // 어린이 잠금 중에 누른 키는 거부
 case (state)
  S_IDLE:                                   // 대기: 코스와 옵션을 고르고 시작을 기다린다
   if (kh) begin
    if (k_start) begin                      // # 시작
     if (door) begin rej = 1; rej_note = N_DOOR; end  // 문이 열려 있으면 시작하지 않는다
     else begin acc = 1; next_state = (delay_h != 0) ? S_DELAY : S_LOCK; end  // 예약이 있으면 예약 대기, 없으면 바로 문 잠금
    end
    else if (k_pause || (course == C_SPIN && key_code >= 4'd5 && key_code <= 4'd8)) rej = 1;   // 탈수만: 물·수온·헹굼·탈수 세기 고정
    else acc = 1;                           // 코스와 옵션 키를 받아들인다(값은 아래 설정 레지스터에서 바꾼다)
   end
  S_DELAY:                                  // 예약 대기
   if (kh && k_cancel) begin acc = 1; next_state = S_IDLE; end  // 0 키: 예약 취소
   else begin
    if (kh) rej = 1;                        // 다른 키는 거부
    if (delay_h == 0 && delay_m == 0 && dly_s == 0) next_state = S_LOCK;  // 예약 시간이 끝나면 시작
   end
  S_LOCK:                                   // 문 잠금: 서보가 움직일 시간 0.5초를 기다린다
   if (door) begin
    next_state = (resuming) ? S_ERR : S_IDLE;  // 이어가던 중이면 오류, 처음 시작이면 대기로
    if (!resuming) begin rej = 1; rej_note = N_DOOR; end
   end
   else begin
    if (kh) rej = 1;
    if (wait_ms >= MS_LOCK) next_state = (resuming) ? resume_state : (course == C_SPIN) ? S_DRAIN : S_FILL;  // 이어가던 중이면 멈췄던 상태로, 탈수만이면 배수로, 아니면 급수로
   end
  S_PAUSE:                                  // 일시정지
   if (door && lvl != 0) next_state = S_ERR;  // 물이 있는데 문이 열리면 오류
   else if (kh && k_pause) begin            // * 키를 다시 누르면 이어간다
    if (door) begin rej = 1; rej_note = N_DOOR; end  // 문이 열려 있으면 이어가지 않는다
    else begin acc = 1; next_state = (lvl != 0) ? resume_state : S_LOCK; end  // 물이 없으면 문이 풀려 있으므로 다시 잠근 뒤 이어간다
   end
   else if (kh && k_cancel) begin acc = 1; next_state = (lvl != 0) ? S_CANCEL : S_IDLE; end  // 0 키: 물이 있으면 배수부터, 없으면 바로 대기
   else if (kh) rej = 1;
  S_ERR:                                    // 오류: 원인을 해결할 때까지 기다린다
   if (kh && k_start) begin                 // # 키로 이어가기
    if (cause_ok) begin acc = 1; next_state = (err_code == E_DE) ? S_LOCK : resume_state; end  // 문 열림은 다시 잠그고, 급수·배수 고장은 멈춘 단계로 바로 간다
    else begin rej = 1; rej_note = N_FIX; end  // 원인이 남아 있으면 거부
   end
   else if (kh && k_cancel) begin acc = 1; next_state = S_CANCEL; end  // 0 키: 세탁 취소
   else if (kh) rej = 1;
  S_CANCEL:                                 // 취소: 남은 물을 뺀다
   if (door) next_state = S_ERR;
   else begin
    if (kh) rej = 1;
    if (lvl == 0) next_state = S_STOP;      // 물이 다 빠지면 드럼 정지로
    else if (phase_cnt >= T_DRAIN) next_state = S_ERR;  // 취소 중에도 배수가 막히면 오류
   end
  S_STOP:                                   // 드럼이 완전히 멈출 때까지 2초 기다린다
   if (door) next_state = S_ERR;
   else begin
    if (kh) rej = 1;
    if (wait_ms >= MS_STOP) next_state = S_UNLOCK;  // 2초 뒤 문 잠금을 푼다
   end
  S_UNLOCK: begin                           // 문 잠금 해제
    if (kh) rej = 1;
    if (wait_ms >= MS_LOCK) next_state = (cancel_flag) ? S_IDLE : S_DONE;  // 취소였으면 대기로, 정상이면 완료로
   end
  S_DONE:                                   // 완료
   if (kh) begin acc = 1; next_state = S_IDLE; end  // 아무 키나 누르면 대기로
   else if (door) next_state = S_IDLE;      // 문을 열면 빨래를 꺼낸 것으로 보고 대기로
  default:   // 동작 상태 S_FILL ~ S_BAL: 공통 예외 먼저
   if (door) next_state = S_ERR;            // 1순위: 문 열림
   else if (kh && k_pause) begin acc = 1; next_state = S_PAUSE; end  // 2순위: * 일시정지
   else if (kh && k_cancel) begin acc = 1; next_state = S_CANCEL; end  // 3순위: 0 취소
   else begin
    if (kh) rej = 1;                        // 진행 중에는 다른 키를 거부
    case (state)                            // 4순위: 단계가 끝났는지 확인
     S_FILL:  if (phase_cnt >= T_FILL) next_state = S_ERR;  // 급수: 300초가 지나도 안 차면 E1 오류
              else if (lvl >= tgt) next_state = (temp_sel != 0) ? S_HEAT : S_WASH;  // 목표 수위가 되면 가열(냉수면 바로 세탁)
     S_HEAT:  if (temp >= ttemp) next_state = S_WASH;  // 가열: 설정 온도가 되면 세탁
     S_WASH:  if (stg_zero) next_state = S_DRAIN;  // 세탁: 남은 시간이 0이면 배수
     S_DRAIN, S_RDRAIN:                     // 배수와 헹굼 배수
              if (lvl == 0) next_state = after_drain;  // 물이 다 빠지면 다음 단계로
              else if (phase_cnt >= T_DRAIN) next_state = S_ERR;  // 120초가 지나도 안 빠지면 E2 오류
     S_RFILL: if (phase_cnt >= T_FILL) next_state = S_ERR;  // 헹굼 급수: 시간 초과면 E1 오류
              else if (lvl >= tgt) next_state = S_RINSE;  // 목표 수위가 되면 헹굼
     S_RINSE: if (stg_zero) next_state = S_CHECK;  // 헹굼: 시간이 끝나면 탁도 판정
     S_CHECK: if (wait_ms >= MS_CHECK) next_state = S_RDRAIN;  // 탁도 판정: 1초 뒤 헹굼 배수
     S_LOOSE: if (stg_zero) next_state = S_SPIN;  // 풀기: 16초 뒤 탈수
     S_SPIN:  if (ramping && unbal && !spin_weak && bal_try != 2'd3) next_state = S_BAL;  // 탈수 가속 중에 쏠리면 재배치(최대 3회)
              else if (stg_zero) next_state = S_STOP;  // 탈수 시간이 끝나면 정지
     S_BAL:   if (wait_ms >= MS_BAL) next_state = S_SPIN;  // 재배치: 3초 뒤 다시 탈수
     default: next_state = S_IDLE;          // 쓰지 않는 상태 번호면 대기로 돌아간다
    endcase
   end
 endcase
end

// ---------------- 3. 무어 출력 ----------------
always @(*) begin
 fill_en = 0; drain_en = 0; heat_en = 0; drum_mode = D_STOP; lock = 0;  // 기본값: 모두 끔. 아래에서 필요한 것만 켠다
 case (state)
  S_LOCK:   lock = 1;                       // 문만 잠근다
  S_FILL:   begin fill_en = 1; lock = 1; end  // 급수
  S_HEAT:   begin heat_en = 1; lock = 1; end  // 가열
  S_WASH:   begin drum_mode = (delicate) ? D_DELI : D_WASH; lock = 1; end  // 세탁: 울·섬세면 부드러운 패턴
  S_DRAIN:  begin drain_en = 1; lock = 1; end  // 배수
  S_RFILL:  begin fill_en = 1; lock = 1; end  // 헹굼 급수
  S_RINSE:  begin drum_mode = (delicate) ? D_DELI : D_WASH; lock = 1; end  // 헹굼: 세탁과 같은 드럼 패턴
  S_CHECK:  lock = 1;                       // 탁도 판정: 드럼을 멈추고 기다린다
  S_RDRAIN: begin drain_en = 1; lock = 1; end  // 헹굼 배수
  S_LOOSE:  begin drain_en = 1; drum_mode = D_LOOSE; lock = 1; end  // 빨래 풀기: 배수를 켠 채 천천히 좌우로
  S_SPIN:   begin drain_en = 1; drum_mode = D_SPIN; lock = 1; end  // 탈수: 빠져나온 물을 계속 뺀다
  S_BAL:    begin drain_en = 1; drum_mode = D_BAL; lock = 1; end  // 재배치: 뭉친 빨래를 좌우로 흩는다
  S_STOP:   lock = 1;                       // 드럼이 멈출 때까지 잠금 유지
  S_PAUSE:  lock = (lvl != 0);   // 물이 남아 있으면 잠금 유지
  S_ERR:    lock = 1;                       // 오류: 장치를 모두 끄고 잠금 유지
  S_CANCEL: begin drain_en = 1; lock = 1; end  // 취소: 남은 물을 뺀다
  default:  lock = 0;                       // 대기, 예약, 해제, 완료: 문 잠금 풀림
 endcase
end

// ---------------- 데이터경로 ----------------
wire enter_new  = (next_state != state);    // 상태가 바뀌는 순간
wire from_pause = (state == S_PAUSE) || (state == S_LOCK && resuming);  // 멈췄다 돌아오는 중. 이때는 남은 시간을 새로 넣지 않는다
wire proc_next  = ((next_state >= S_FILL) && (next_state <= S_SPIN)) || (next_state == S_CANCEL);  // 다음이 시간을 세는 단계인가
wire cnt_on     = running || (state == S_CANCEL);  // 단계 시간을 세는 중인가
wire start_go   = (state == S_IDLE) && ((next_state == S_LOCK) || (next_state == S_DELAY));  // 시작 버튼이 받아들여진 순간
wire chk_end    = (state == S_CHECK) && (next_state == S_RDRAIN);  // 탁도 판정이 끝나는 순간. 헹굼 1회를 마친 것으로 센다

// 실제 ms 대기: 상태가 바뀔 때마다 0
always @(posedge clk or posedge rst) begin
 if (rst) wait_ms <= 0;
 else if (enter_new) wait_ms <= 0;          // 새 상태에 들어가면 0부터
 else if (tick_1k && wait_ms != 15'h7fff) wait_ms <= wait_ms + 1;  // 1 ms마다 +1, 최댓값에서 멈춘다
end

// 기계 초 단계 카운터: 새 동작 상태에 들어갈 때만 0 (일시정지·재잠금 복귀는 이어서)
always @(posedge clk or posedge rst) begin
 if (rst) phase_cnt <= 0;
 else if (enter_new && proc_next && !from_pause) phase_cnt <= 0;  // 새 단계면 0부터. 일시정지에서 돌아오면 이어서 센다
 else if (cnt_on && tick_m && phase_cnt != 16'hffff) phase_cnt <= phase_cnt + 1;  // 기계 시간 1초마다 +1
end

// 설정 레지스터(대기 상태에서 키로 바꾼다) + 예약 카운트다운
always @(posedge clk or posedge rst) begin
 if (rst) begin
  course <= C_STD; water_sel <= 4'd7; rinse_set <= 3'd2; spin_lv <= 2'd3; temp_sel <= 2'd2;  // 처음 값은 표준 코스: 물 70%, 헹굼 2, 탈수 강, 40도
  delay_h <= 0; delay_m <= 0; dly_s <= 0;   // 예약 없음
 end
 else if (state == S_IDLE && acc) begin     // 대기 중에 받아들인 키만 설정을 바꾼다
  case (key_code)
   4'd1, 4'd2, 4'd3, 4'd4, 4'd11: begin     // 코스 키와 0 키
    course <= key_course; water_sel <= water_def_n; rinse_set <= rinse_def_n; spin_lv <= spin_def_n; temp_sel <= temp_def_n;  // 그 코스의 기본값을 한꺼번에 넣는다
    if (key_code == 4'd11) delay_h <= 0;    // 0 키는 예약도 지운다
   end
   4'd5:  water_sel <= (water_sel >= 4'd10) ? 4'd1 : water_sel + 4'd1;   // 10 -> 20 -> ... -> 100 -> 10%
   4'd6:  temp_sel <= temp_sel + 2'd1;      // 냉수 -> 30 -> 40 -> 60 -> 냉수(2비트라 저절로 돌아간다)
   4'd7:  rinse_set <= (rinse_set >= 3'd5) ? 3'd1 : rinse_set + 3'd1;  // 1 -> 2 -> ... -> 5 -> 1회
   4'd8:  spin_lv <= spin_lv + 2'd1;        // 없음 -> 약 -> 중 -> 강 -> 없음
   4'd9:  delay_h <= (delay_h >= 4'd12) ? 4'd0 : delay_h + 4'd1;  // 0 -> 1 -> ... -> 12시간 -> 0
   4'd12: begin delay_m <= 0; dly_s <= 0; end  // # 시작: 예약을 정각부터 센다
   default: ;
  endcase
 end
 else if (state == S_DELAY && tick_m) begin  // 예약 중에는 기계 1초마다 시:분:초를 줄인다
  if (dly_s != 0) dly_s <= dly_s - 1;
  else if (delay_m != 0) begin delay_m <= delay_m - 1; dly_s <= 6'd59; end  // 초가 0이면 분에서 빌려 온다
  else if (delay_h != 0) begin delay_h <= delay_h - 1; delay_m <= 6'd59; dly_s <= 6'd59; end  // 분도 0이면 시간에서 빌려 온다
 end
end

// 한 번의 세탁 동안 쓰는 레지스터
always @(posedge clk or posedge rst) begin
 if (rst) begin
  rinse_done <= 0; extra <= 0; bal_try <= 0; spin_weak <= 0;
  cancel_flag <= 0; resuming <= 0; resume_state <= S_IDLE; err_code <= E_NONE;
 end
 else begin
  if (start_go || next_state == S_IDLE) begin  // 새로 시작하거나 대기로 돌아가면 모두 지운다
   rinse_done <= 0; extra <= 0; bal_try <= 0; spin_weak <= 0; cancel_flag <= 0; resuming <= 0;
  end
  else begin
   if (chk_end) begin
    rinse_done <= rinse_done + 3'd1;        // 헹굼 1회 끝
    if (add_rinse) extra <= extra + 2'd1;   // 탁하면 헹굼 1회 추가
   end
   if (state == S_SPIN && next_state == S_BAL) bal_try <= bal_try + 2'd1;  // 재배치 횟수 +1
   if (state == S_SPIN && ramping && unbal && !spin_weak && bal_try == 2'd3) spin_weak <= 1;  // 3번 해도 쏠리면 약한 탈수로 바꾼다
   if (next_state == S_CANCEL) cancel_flag <= 1;  // 취소 표시. 잠금을 푼 뒤 완료가 아니라 대기로 간다
   if ((state == S_PAUSE || state == S_ERR) && next_state == S_LOCK) resuming <= 1;  // 다시 잠근 뒤 이어가야 한다고 표시
   else if (state == S_LOCK && enter_new) resuming <= 0;  // 잠금이 끝나면 표시를 지운다
  end
  // 복귀할 상태: 일시정지에서 왔거나 재잠금 중이면 그대로 둔다
  if (next_state == S_PAUSE && state != S_PAUSE) resume_state <= state;  // 일시정지: 원래 상태를 저장
  else if (next_state == S_ERR && state != S_ERR && state != S_PAUSE && state != S_LOCK) resume_state <= state;  // 오류: 원래 상태를 저장(이미 저장된 경우는 덮어쓰지 않는다)
  if (next_state == S_ERR && state != S_ERR)
   err_code <= (door) ? E_DE : (state == S_FILL || state == S_RFILL) ? E_E1 : E_E2;  // 문이 열렸으면 dE, 급수 중이면 E1, 나머지는 배수 문제 E2
  else if (state == S_ERR && enter_new) err_code <= E_NONE;  // 오류에서 나가면 지운다
 end
end

// 단계 남은 시간: 들어갈 때 예상값을 넣고 1초씩 줄인다
wire lvl_next = (next_state == S_FILL) || (next_state == S_RFILL) || (next_state == S_DRAIN) ||  // 수위나 수온으로 시간을 정하는 단계
                (next_state == S_RDRAIN) || (next_state == S_CANCEL) || (next_state == S_HEAT);
wire tim_next = (next_state == S_WASH) || (next_state == S_RINSE) || (next_state == S_LOOSE) || (next_state == S_SPIN);  // 정해진 시간 동안 하는 단계
wire stg_load = enter_new && (lvl_next || (tim_next && !from_pause && state != S_BAL));  // 남은 시간을 새로 넣는 순간. 이어가기와 재배치 뒤에는 넣지 않는다
wire stg_run  = (state == S_FILL) || (state == S_RFILL) || (state == S_HEAT) || (state == S_WASH) ||  // 단계 남은 시간을 줄이는 상태
                (state == S_DRAIN) || (state == S_RDRAIN) || (state == S_RINSE) || (state == S_LOOSE) ||
                (state == S_SPIN) || (state == S_CANCEL);
wire stg_tick = (state == S_LOOSE) ? tick_1s : tick_m;   // 풀기는 실제 시간

// 전체 남은 시간(분·초를 따로 세서 나눗셈을 피한다)
// 판정·풀기·재배치는 실제 시간으로 도는 단계라 실제 1초마다 줄인다(배속 때 한꺼번에 줄지 않게)
wire real_st  = (state == S_CHECK) || (state == S_LOOSE) || (state == S_BAL);  // 실제 시간으로 도는 단계: 판정, 풀기, 재배치
wire rem_tick = (real_st) ? tick_1s : tick_m;  // 실제 시간 단계는 실제 1초, 나머지는 기계 1초마다 줄인다
always @(posedge clk or posedge rst) begin
 if (rst) begin rem_min <= 0; rem_sec <= 0; end
 else if (start_go) begin rem_min <= rem_calc; rem_sec <= 0; end  // 시작할 때 전체 예상 시간을 넣는다
 else if (next_state == S_DONE) begin rem_min <= 0; rem_sec <= 0; end  // 완료하면 00:00
 else if (chk_end && add_rinse) rem_min <= rem_min + fd_m + 7'd4;  // 헹굼을 추가하면 급배수 + 헹굼 4분을 더한다
 else if (stg_load && next_state == S_SPIN) begin rem_min <= {4'd0, spin_m}; rem_sec <= 0; end  // 마지막 단계: 탈수 시간으로 보정
 else if (running && rem_tick) begin
  if (rem_sec != 0) rem_sec <= rem_sec - 1;  // 초를 1 줄인다
  else if (rem_min != 0) begin rem_min <= rem_min - 1; rem_sec <= 6'd59; end  // 초가 0이면 분에서 빌려 온다
 end
end

// (단계 남은 시간 레지스터는 아래)
wire [15:0] drain_x = lvl * 8'd85;                        // 수위/3 근사 (x*85>>8)
wire [6:0]  dtemp   = (ttemp > temp) ? ttemp - temp : 7'd0;  // 더 올려야 하는 온도
wire [9:0]  heat_s  = dtemp * 3'd6;         // 1도에 6초
reg  [8:0]  ld_s;                           // 넣을 값(초)
reg  [4:0]  ld_m;                           // 넣을 값(분)
reg         ld_by_s;                        // 1이면 초로, 0이면 분으로 넣는다
always @(*) begin
 ld_s = 0; ld_m = 0; ld_by_s = 1;           // 기본값
 case (next_state)
  S_FILL, S_RFILL:             ld_s = (lvl < tgt) ? {1'b0, tgt - lvl} : 9'd0;  // 급수: 1초에 1씩 차므로 남은 수위가 곧 초
  S_DRAIN, S_RDRAIN, S_CANCEL: ld_s = {1'b0, drain_x[15:8]};  // 배수: 1초에 3씩 빠지므로 수위 / 3
  S_HEAT:                      ld_s = heat_s[8:0];  // 가열: 남은 온도 x 6초
  S_LOOSE:                     ld_s = 9'd16;  // 풀기: 16초
  S_WASH:  begin ld_by_s = 0; ld_m = wash_m; end  // 세탁: 코스마다 다른 분
  S_RINSE: begin ld_by_s = 0; ld_m = 5'd4; end  // 헹굼: 4분
  S_SPIN:  begin ld_by_s = 0; ld_m = {2'b00, spin_m}; end  // 탈수: 세기마다 다른 분
  default: ;
 endcase
end
// 초 -> 분:초 (최대 299초, 비교 4번)
wire [2:0] ld_sm = (ld_s >= 9'd240) ? 3'd4 : (ld_s >= 9'd180) ? 3'd3 :  // 몇 분인지 비교로 구한다(나눗셈 회로를 쓰지 않는다)
                   (ld_s >= 9'd120) ? 3'd2 : (ld_s >= 9'd60)  ? 3'd1 : 3'd0;
wire [8:0] ld_ss = ld_s - ld_sm * 6'd60;    // 나머지 초

always @(posedge clk or posedge rst) begin
 if (rst) begin stg_min <= 0; stg_sec <= 0; end
 else if (stg_load) begin                   // 단계에 들어갈 때 예상 시간을 넣는다
  if (ld_by_s) begin stg_min <= {2'b00, ld_sm}; stg_sec <= ld_ss[5:0]; end
  else begin stg_min <= ld_m; stg_sec <= 0; end
 end
 else if (stg_run && stg_tick) begin        // 1초마다 줄인다
  if (stg_sec != 0) stg_sec <= stg_sec - 1;
  else if (stg_min != 0) begin stg_min <= stg_min - 1; stg_sec <= 6'd59; end  // 초가 0이면 분에서 빌려 온다
 end
end

// 지속 경고(조합회로)
always @(*) begin
 if (state == S_BAL) warn_code = W_BAL;     // 재배치 중
 else if ((state == S_FILL || state == S_RFILL) && phase_cnt >= T_SLOWF) warn_code = W_FILL;  // 급수가 180초를 넘었다
 else if ((state == S_DRAIN || state == S_RDRAIN) && phase_cnt >= T_SLOWD) warn_code = W_DRAIN;  // 배수가 60초를 넘었다
 else if (spin_weak && state == S_SPIN) warn_code = W_UE;  // 쏠린 채 약하게 탈수 중
 else warn_code = W_NONE;                   // 경고 없음
end

// 일시 안내 2초
assign note_on = (note_ms != 0);
always @(posedge clk or posedge rst) begin
 if (rst) begin note_code <= N_NONE; note_ms <= 0; end
 else if (rej) begin note_code <= rej_note; note_ms <= 11'd2000; end  // 키를 거부했을 때
 else if (chk_end && add_rinse) begin note_code <= N_RINSE; note_ms <= 11'd2000; end  // 헹굼을 추가했을 때
 else if (state != S_PAUSE && next_state == S_PAUSE && lvl != 0) begin note_code <= N_WATER; note_ms <= 11'd2000; end  // 물이 있는 채로 일시정지했을 때
 else if (state == S_ERR && enter_new) note_ms <= 0;        // 오류에서 벗어나면 남은 안내를 지운다
 else if (tick_1k && note_ms != 0) note_ms <= note_ms - 1;  // 1 ms마다 줄여 2초 뒤 사라진다
end

// 소리 이벤트(1클럭 펄스)
always @(posedge clk or posedge rst) begin
 if (rst) begin
  ev_key <= 0; ev_reject <= 0; ev_start <= 0; ev_done <= 0; ev_note <= 0; warn_prev <= W_NONE;
 end
 else begin
  warn_prev <= warn_code;                   // 한 클럭 전 값을 기억한다
  ev_key    <= acc;                         // 키를 받아들임
  ev_reject <= rej;                         // 키를 거부
  ev_start  <= start_go;                    // 세탁 시작
  ev_done   <= (next_state == S_DONE) && (state != S_DONE);  // 완료 상태에 들어가는 순간
  ev_note   <= (chk_end && add_rinse) || (warn_code != W_NONE && warn_prev == W_NONE);  // 헹굼 추가 또는 경고가 새로 생긴 순간
 end
end

endmodule
