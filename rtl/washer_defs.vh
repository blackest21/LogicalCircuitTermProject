// 공통 상수 (washer_ctrl, lcd_fmt, seg_fmt, led_status가 함께 쓴다)
// Vivado: 이 파일도 Add Sources로 넣는다(파일 종류 Verilog Header).

// 상태 인코딩: S_FILL ~ S_SPIN 은 번호가 이어지게 둔다(running 판정용)
localparam S_IDLE   = 5'd0,  S_DELAY  = 5'd1,  S_LOCK   = 5'd2,
           S_FILL   = 5'd3,  S_HEAT   = 5'd4,  S_WASH   = 5'd5,
           S_DRAIN  = 5'd6,  S_RFILL  = 5'd7,  S_RINSE  = 5'd8,
           S_CHECK  = 5'd9,  S_RDRAIN = 5'd10, S_LOOSE  = 5'd11,
           S_SPIN   = 5'd12, S_BAL    = 5'd13, S_STOP   = 5'd14,
           S_UNLOCK = 5'd15, S_DONE   = 5'd16, S_PAUSE  = 5'd17,
           S_ERR    = 5'd18, S_CANCEL = 5'd19;

// 코스
localparam C_STD = 3'd0, C_QUICK = 3'd1, C_WOOL = 3'd2, C_SPIN = 3'd3;

// 드럼 모드
localparam D_STOP = 3'd0, D_LOOSE = 3'd1, D_WASH = 3'd2,
           D_DELI = 3'd3, D_SPIN  = 3'd4, D_BAL  = 3'd5;

// 오류 코드
localparam E_NONE = 2'd0, E_E1 = 2'd1, E_E2 = 2'd2, E_DE = 2'd3;

// 일시 안내(2초)
localparam N_NONE = 3'd0, N_DOOR = 3'd1, N_CHILD = 3'd2, N_KEY = 3'd3,
           N_FIX  = 3'd4, N_RINSE = 3'd5, N_WATER = 3'd6;

// 지속 경고
localparam W_NONE = 3'd0, W_FILL = 3'd1, W_DRAIN = 3'd2, W_UE = 3'd3, W_BAL = 3'd4;
