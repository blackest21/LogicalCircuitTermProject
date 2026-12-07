# FPGA 드럼 세탁기 제어기

Verilog로 만든 드럼 세탁기 제어기입니다. 키패드로 코스를 고르고 시작하면 **문 잠금 → 급수 → 가열 → 세탁 → 배수 → 헹굼 → 탈수 → 문 열림**까지 자동으로 진행합니다. 문 열림, 급수·배수 고장, 세탁물 쏠림, 탁한 헹굼물 같은 상황도 처리합니다.

논리회로설계및실험 텀프로젝트이며, 보드의 모터·화면·센서를 세탁기 부품처럼 사용합니다.

| 항목 | 내용 |
|---|---|
| 보드 / FPGA | COMBO II-DLD / Spartan-7 `xc7s75fgga484-1` |
| 클럭 | `FPGA_CLK1` = **1 MHz** (단일 클럭) |
| 언어 / 도구 | Verilog / Vivado 2020.1, Icarus Verilog 13 |
| 구조 | 20개 상태의 무어형 FSM + 카운터·설정 레지스터 + 장치별 드라이버 |
| 최상위 모듈 | `washer_top`(시연용), `board_test_top`(장치 점검용) |

> **현재 상태:** 시뮬레이션과 Vivado 비트스트림 생성까지 마쳤습니다. 보드에서는 키패드(SW4 OFF)와 CdS 읽기를 확인했고, 그 결과로 탁도 판정(CdS 값이 `TH`보다 낮으면 탁함)과 수위 막대(10칸 절대값)를 고쳤습니다. **고친 비트스트림의 동작은 보드에서 다시 확인해야 합니다.** 확인 순서는 [실습 시나리오](docs/SCENARIO.md), 보드에서 맞춰야 할 값은 [보드에서 맞출 값](#보드에서-맞출-값), 지금까지의 과정은 [개발 과정](#개발-과정)에 정리했습니다.

## 목차

1. [무엇이 실제이고 무엇이 가상인가](#무엇이-실제이고-무엇이-가상인가)
2. [사용 방법](#사용-방법)
3. [전체 구조](#전체-구조)
4. [주 FSM](#주-fsm-washer_ctrl)
5. [핵심 코드 설명](#핵심-코드-설명)
6. [모듈 목록](#모듈-목록)
7. [시뮬레이션](#시뮬레이션)
8. [Vivado 빌드와 보드에 올리기](#vivado-빌드와-보드에-올리기)
9. [보드에서 맞출 값](#보드에서-맞출-값)
10. [개발 과정](#개발-과정)

DIP 스위치별로 상황을 만들어 보는 실습 대본은 [`docs/SCENARIO.md`](docs/SCENARIO.md)에 따로 정리했습니다.

## 무엇이 실제이고 무엇이 가상인가

보드에는 물, 히터, 수위 센서가 없습니다. 그래서 일부는 FPGA 안에서 계산하거나 DIP 스위치로 대신합니다.

| 세탁기 요소 | 구현 방법 |
|---|---|
| 드럼 | 스텝모터 |
| 문 잠금장치 | 서보모터 |
| 수위·수온 | [`plant_model`](rtl/plant_model.v)이 계산. 수위는 DAC를 거쳐 전압계 막대로 출력 |
| 탁도 센서 | CdS 빛 센서의 밝기를 SPI ADC로 읽어 대신 사용 |
| 문 열림, 급수 차단, 배수 막힘, 쏠림 | DIP 스위치 |
| 조작부와 표시부 | 키패드, Text LCD, 7-segment, LED, Full Color LED, Piezo |

## 사용 방법

아래는 `washer_top` 기준입니다. **DIP8을 켜야 동작하고, 끄면 전체가 리셋됩니다.**

### 키패드

| 키 | 기능 |
|:-:|---|
| `1` `2` `3` `4` `9` | 코스: 표준, 쾌속, 울·섬세, 이불, 탈수만 |
| `5` | 헹굼 횟수 (1~5회) |
| `6` | 탈수 세기 (없음 → 약 → 중 → 강) |
| `7` | 수온 (냉수 → 30 → 40 → 60 °C) |
| `8` | 예약 (0~12시간) |
| `#` | 시작. 오류 원인을 해결한 뒤에는 이어서 진행 |
| `*` | 일시정지 / 다시 진행 |
| `0` | 대기 중에는 표준 코스로 초기화하고 예약을 지움. 예약 중에는 예약 취소. 진행 중·일시정지·오류 상태에서는 세탁 취소 |

코스와 옵션(`1`~`9`)은 대기 중에만 바꿀 수 있습니다. 탈수만 코스에서는 `5`, `6`, `7`을 쓸 수 없습니다. 완료 화면에서는 아무 키나 누르면 대기 화면으로 돌아갑니다.

### DIP 스위치

| DIP | 켰을 때 |
|:-:|---|
| 1 | 문이 열림 |
| 2 | 물이 들어오지 않음 |
| 3 | 물이 빠지지 않음 |
| 4 | 탈수 가속 중 쏠림 감지. 대기 중에는 7-segment에 ADC 값 표시 |
| 5 | 빠른 시연: 기계 시간 1초를 실제 16 ms로 진행 (약 60배) |
| 6 | ADC 값과 관계없이 물이 탁하다고 판단 |
| 7 | 어린이 잠금 (대기·완료 상태가 아니면 키 입력 무시) |
| 8 | 동작 (끄면 리셋) |

DIP마다 어떤 순서로 조작하면 어떤 화면과 소리가 나와야 하는지는 [실습 시나리오](docs/SCENARIO.md#dip별-시나리오)에 있습니다.

### 코스

코스별 값은 [`course_rom`](rtl/course_rom.v)에 있습니다. 수위는 0~255 범위의 내부 값입니다.

| 코스 | 목표 수위 | 수온 | 세탁 | 헹굼 | 탈수 | 예상 시간 |
|---|:-:|:-:|:-:|:-:|:-:|:-:|
| 표준 | 170 | 40 °C | 12분 | 2회 | 강 | 42분 |
| 쾌속 | 120 | 냉수 | 5분 | 1회 | 중 | 20분 |
| 울·섬세 | 170 | 30 °C | 8분 | 2회 | 약 | 33분 |
| 이불 | 230 | 40 °C | 15분 | 3회 | 중 | 55분 |
| 탈수만 | - | - | - | - | 강 | 8분 |

예상 시간은 기본 옵션과 일반 속도 기준입니다. 빠른 시연(DIP5)에서는 시뮬레이션 기준으로 표준 코스가 약 1분 걸립니다.

### 표시 장치

| 장치 | 표시 내용 |
|---|---|
| Text LCD | 현재 단계, 남은 시간, 안내, 경고, 오류 |
| 8자리 7-segment | 수위(%) · 수온 · CdS 값(%, 가리면 작아짐) · 드럼 방향(`F`/`r`/`-`) · 속도 |
| 1자리 7-segment | 대기 중에는 설정한 헹굼 횟수, 진행 중에는 남은 횟수, 오류 때는 `E` 깜박임 |
| LED1~8 | 예약 · 급수 · 가열 · 세탁 · 헹굼 · 배수 · 탈수 · 문 잠김 |
| Full Color LED1~4 | 운전 상태 · 수온 · 탁도 · 문 상태 |
| 전압계 막대 | 수위 |
| Piezo | 키음, 거부음, 시작음, 알림음, 종료 멜로디, 오류 경보 |

## 전체 구조

[`washer_top`](rtl/washer_top.v)은 핀과 모듈을 연결합니다. `washer_ctrl`이 **무엇을 할지** 정하면, 각 드라이버가 장치에 맞는 **신호를 만듭니다.**

```mermaid
flowchart LR
    subgraph IN["입력"]
        KEY["키패드"] --> KIN["key_in"]
        KIN --> ICK["in_cond x12"]
        ICK --> KENC["key_enc"]
        DIP["DIP 1~7"] --> ICD["in_cond x7"]
        CDS["CdS 센서와 ADC"] --> ADC["adc_if"]
    end

    KENC --> CTRL["washer_ctrl<br/>주 FSM, 카운터, 설정"]
    ICD --> CTRL
    ADC --> CTRL
    ROM["course_rom"] --> CTRL
    CTRL -->|"급수, 배수, 가열"| PLANT["plant_model<br/>가상 세탁조"]
    PLANT -->|"수위, 수온"| CTRL

    subgraph OUT["출력"]
        DRUM["drum_drv"] --> STEP["스텝모터"]
        LOCK["lock_drv"] --> SERVO["서보모터"]
        BUZ["buzzer"] --> PIEZO["Piezo"]
        LFMT["lcd_fmt"] --> LDRV["lcd_drv"] --> LCD["Text LCD"]
        SFMT["seg_fmt"] --> SCAN["seg8_scan"] --> SEG8["8자리 7-segment"]
        SFMT --> SEG1["1자리 7-segment"]
        LEDS["led_status"] --> LED["LED, Full Color LED"]
        DAC["dac_if"] --> VM["전압계 막대"]
    end

    CTRL --> DRUM
    CTRL --> LOCK
    CTRL --> BUZ
    CTRL --> LFMT
    CTRL --> SFMT
    CTRL --> LEDS
    PLANT --> DAC
```

그림에서는 주요 흐름만 나타냈습니다. `tick_gen`이 여러 모듈에 보내는 시간 신호, DIP과 가상 세탁조의 연결, 표시 모듈로 가는 일부 값은 생략했습니다.

### 설계 원칙

- **클럭은 하나만 사용:** 모든 플립플롭은 1 MHz 클럭으로 동작합니다. 느린 동작에는 분주 클럭 대신 **1클럭짜리 enable 펄스**를 사용합니다.
- **제어와 장치 신호를 분리:** FSM은 `drum_mode`, `lock`, `fill_en` 같은 명령만 내보냅니다. 모터 펄스나 PWM은 드라이버가 만듭니다.
- **실제 시간과 기계 시간을 분리:** 빠른 시연에서도 모터 회전 패턴과 소리는 원래 속도를 유지하고, 세탁 시간과 수위 변화만 빨라집니다.
- **나눗셈 회로를 쓰지 않음:** 남은 시간은 분과 초를 따로 세고, 퍼센트는 `(x * 25) >> 6`으로 근사합니다. 이 방식에서는 최댓값 255가 99로 표시됩니다. 클럭 주기를 정하는 `/`는 합성할 때 미리 계산되는 상수입니다.

## 주 FSM (`washer_ctrl`)

[`washer_ctrl.v`](rtl/washer_ctrl.v)가 이 프로젝트의 핵심입니다. 상태 번호와 공통 코드는 [`washer_defs.vh`](rtl/washer_defs.vh)에 있습니다.

### 정상 동작

```mermaid
stateDiagram-v2
    [*] --> IDLE
    IDLE --> DELAY: 시작, 예약 있음
    IDLE --> LOCK: 시작, 예약 없음
    DELAY --> LOCK: 예약 시간 끝
    DELAY --> IDLE: 예약 취소
    LOCK --> FILL: 일반 코스
    LOCK --> DRAIN: 탈수만 코스
    FILL --> HEAT: 목표 수위, 온수
    FILL --> WASH: 목표 수위, 냉수
    HEAT --> WASH: 목표 수온
    WASH --> DRAIN: 시간 끝
    DRAIN --> RFILL: 헹굼 남음
    DRAIN --> LOOSE: 헹굼 없음
    RFILL --> RINSE: 목표 수위
    RINSE --> CHECK: 시간 끝
    CHECK --> RDRAIN: 탁도 확인 끝
    RDRAIN --> RFILL: 헹굼 남음
    RDRAIN --> LOOSE: 헹굼 끝, 탈수 있음
    RDRAIN --> STOP: 헹굼 끝, 탈수 없음
    LOOSE --> SPIN: 풀기 끝
    SPIN --> BAL: 가속 중 쏠림
    BAL --> SPIN: 3초 뒤
    SPIN --> STOP: 시간 끝
    STOP --> UNLOCK: 2초 뒤
    UNLOCK --> DONE: 정상 완료
    DONE --> IDLE: 키 입력 또는 문 열림
```

| 상태 | 하는 일 |
|---|---|
| `IDLE` / `DELAY` | 설정과 시작 대기 / 예약 시간 카운트다운 |
| `LOCK` / `UNLOCK` | 문 잠금 / 잠금 해제 (각각 0.5초 대기) |
| `FILL` / `HEAT` / `WASH` / `DRAIN` | 급수 / 가열 / 세탁 / 배수 |
| `RFILL` / `RINSE` / `CHECK` / `RDRAIN` | 헹굼 급수 / 헹굼 / 탁도 확인 / 헹굼 배수 |
| `LOOSE` / `SPIN` / `BAL` | 빨래 풀기 / 탈수 / 쏠림 재배치 |
| `STOP` / `DONE` | 드럼이 멈출 때까지 대기 / 완료 |
| `PAUSE` / `ERR` / `CANCEL` | 일시정지 / 오류 / 취소 후 배수 |

### 예외 처리

아래의 **진행 상태**는 `FILL`부터 `BAL`까지를 뜻합니다. 이 구간의 상태 번호를 연속으로 두어, `running` 조건 하나로 진행 중인지 판단합니다.

```mermaid
stateDiagram-v2
    state "진행 상태 (FILL ~ BAL)" as RUN
    RUN --> PAUSE: 일시정지
    RUN --> ERR: 문 열림 또는 시간 초과
    RUN --> CANCEL: 취소
    PAUSE --> RUN: 재개, 물 있음
    PAUSE --> LOCK: 재개, 물 없음
    PAUSE --> ERR: 물이 있는데 문 열림
    PAUSE --> CANCEL: 취소, 물 있음
    PAUSE --> IDLE: 취소, 물 없음
    ERR --> RESUME: 급수나 배수 문제 해결
    ERR --> LOCK: 문 닫고 재개
    ERR --> CANCEL: 취소
    LOCK --> RESUME: 다시 잠금
    LOCK --> ERR: 재잠금 중 문 열림
    CANCEL --> STOP: 배수 끝
    CANCEL --> ERR: 문 열림 또는 배수 시간 초과
    STOP --> ERR: 문 열림
    STOP --> UNLOCK: 2초 뒤
    UNLOCK --> IDLE: 취소한 경우
    state "멈췄던 상태 (resume_state)" as RESUME
```

`RESUME`은 별도의 상태가 아니라 `resume_state`에 저장한 상태로 돌아간다는 뜻입니다. 오류는 진행 상태뿐 아니라 `CANCEL`이나 `STOP`에서도 발생할 수 있어서, 원래 있던 상태로 돌아갑니다. 처음 시작할 때 `LOCK`에서 문이 열리면 오류로 처리하지 않고 `IDLE`로 돌아갑니다.

| 상황 | 처리 |
|---|---|
| 문 열림 (`dE`) | 드럼을 멈추고 경보를 울림. 문을 닫고 `#`을 누르면 **문을 다시 잠근 뒤** 이어서 진행 |
| 급수 이상 (`E1`) | 기계 시간 180초가 지나면 경고, 300초가 지나면 오류 |
| 배수 이상 (`E2`) | 기계 시간 60초가 지나면 경고, 120초가 지나면 오류. 취소 배수 중에는 사전 경고 없이 120초에 오류 |
| 원인을 해결하지 않고 `#` 입력 | 다시 진행하지 않고 `!FIX CAUSE FIRST` 표시 |
| 탁한 헹굼물 | 마지막 헹굼 후에도 탁하면 헹굼 추가 (최대 2회) |
| 세탁물 쏠림 | 탈수 가속 중 감지하면 재배치 (최대 3회). 그 뒤에도 쏠려 있으면 약하게 탈수 |
| 일시정지 | 물이 있으면 문을 잠근 채 유지하고, 물이 없으면 잠금 해제 |

## 핵심 코드 설명

코드를 처음 본다면 **`washer_top` → `washer_defs.vh` → `washer_ctrl` → `plant_model` → 관심 있는 드라이버** 순서로 보는 것을 추천합니다. 아래의 코드는 설명에 필요한 부분만 옮긴 것입니다.

### 1. FSM을 세 부분으로 나누기: [`washer_ctrl`](rtl/washer_ctrl.v)

FSM은 **상태 저장 / 다음 상태 결정 / 출력 결정**으로 나뉩니다.

```verilog
// 1. 상태 저장
always @(posedge clk or posedge rst) begin
 if (rst) state <= S_IDLE;
 else state <= next_state;
end

// 2. 다음 상태 결정: 기본값은 현재 상태 유지
always @(*) begin
 next_state = state;
 case (state)
  // 상태별 조건
 endcase
end

// 3. 출력 결정: 기본값을 정한 뒤 필요한 값만 변경
always @(*) begin
 fill_en = 0; drain_en = 0; heat_en = 0; drum_mode = D_STOP; lock = 0;
 case (state)
  S_FILL: begin fill_en = 1; lock = 1; end
  // ...
 endcase
end
```

- **래치를 막는 방법:** 조합회로의 맨 앞에서 기본값을 정해, 값이 정해지지 않는 경우를 없앴습니다.
- **예외의 우선순위:** 진행 상태에서는 **문 열림 → 일시정지 → 취소**를 먼저 확인한 뒤 정상적인 상태 변화를 처리합니다.
- **장치 명령:** 급수·배수·가열·드럼·잠금 명령은 입력에 바로 반응하지 않고 현재 상태에 따라 정해집니다. 이 중 세탁·헹굼의 드럼 방식은 저장된 코스를, 일시정지 중 잠금은 수위 레지스터를 함께 확인합니다.

### 2. 멈췄던 곳에서 이어서 하기: [`washer_ctrl`](rtl/washer_ctrl.v)

일시정지하거나 오류가 나면 그때의 상태를 `resume_state`에 저장합니다.

```verilog
if (next_state == S_PAUSE && state != S_PAUSE) resume_state <= state;
else if (next_state == S_ERR && state != S_ERR && state != S_PAUSE && state != S_LOCK)
 resume_state <= state;
```

`PAUSE`나 `LOCK`에서 오류가 나도 저장된 상태를 바꾸지 않습니다. 그래서 일시정지 중에 문이 열려도 **원래 하던 단계**로 돌아갈 수 있습니다. 문을 다시 잠글 때는 `resuming`으로 처음 시작하는 경우와 구분합니다.

세탁·헹굼·풀기·탈수의 남은 시간은 멈춘 동안 그대로 유지됩니다. 급수·배수·가열은 재개할 때 현재 수위나 수온으로 예상 시간을 다시 계산합니다.

### 3. 클럭 하나로 시간 만들기: [`tick_gen`](rtl/tick_gen.v)

```verilog
assign tick_1k = (c1 == DIV - 1);                                  // 1 ms
assign tick_m  = tick_1k && (cm >= ((fast) ? 10'd15 : 10'd999));   // 기계 시간 1초
assign tick_1s = tick_1k && (cs == 10'd999);                       // 실제 시간 1초
```

| 신호 | 간격 | 주요 용도 |
|---|---|---|
| `tick_1k` | 1 ms | 입력 정리, 모터 패턴, 소리, 화면 스캔 |
| `tick_1s` | 실제 1초 | 빨래 풀기 시간. 풀기·탁도 확인·재배치 중의 전체 남은 시간 |
| `tick_m` | 1초, 빠른 시연에서는 16 ms | 세탁·헹굼·탈수 시간, 수위, 수온, 예약 |

### 4. 버튼 신호 정리하기: [`in_cond`](rtl/in_cond.v), [`key_enc`](rtl/key_enc.v)

외부 입력은 클럭과 맞지 않는 순간에 바뀔 수 있고, 버튼은 누를 때 값이 여러 번 튈 수 있습니다. 그래서 다음 순서로 처리합니다.

1. **2단 동기화:** 입력을 플립플롭 두 개에 통과시켜 메타스테이빌리티의 영향을 줄입니다.
2. **디바운스:** 1 ms마다 확인해서 **8번 연속** 기존 값과 다를 때만 값을 바꿉니다.
3. **상승 엣지 감지:** 키를 누른 순간에만 1클럭 펄스를 만듭니다. 길게 눌러도 한 번만 입력됩니다.

```verilog
assign pulse = level & ~prev;
```

여러 키의 펄스가 같은 클럭에 들어오면 `key_enc`가 **번호가 작은 키**를 선택합니다. 리셋(DIP8)은 걸릴 때 바로 적용되고, 풀릴 때는 2단 동기화를 거칩니다.

### 5. 키패드의 두 가지 연결 방식: [`key_in`](rtl/key_in.v)

| `KEY_MODE` | 방식 |
|:-:|---|
| `0` (기본) | 키마다 핀 하나를 읽음 |
| `1` | 4×3 행렬을 1 ms마다 한 행씩 읽음 (전체 4 ms) |

행렬 방식에서는 선택한 행만 구동하고 다른 행은 `Z`로 둡니다. 그래서 같은 열의 키를 함께 눌러도 서로 다른 출력끼리 충돌하지 않습니다. 보드의 SW4로 두 방식 중 하나를 고르므로 **빌드할 때도 선택할 수 있게** 했습니다. 보드에서는 `KEY_MODE=0`을 SW4 OFF(PUSH SWITCH)로 두고 키가 입력되는 것을 확인했습니다.

### 6. 가상 세탁조: [`plant_model`](rtl/plant_model.v)

```verilog
if (fill_en && !no_supply && lvl != 8'd255) lvl <= lvl + 1;
else if (drain_en && !clogged) lvl <= (lvl < 8'd3) ? 8'd0 : lvl - 8'd3;
```

- **수위:** 기계 시간 1초마다 급수 중에는 1씩 늘고, 배수 중에는 3씩 줄어듭니다.
- **수온:** 15 °C에서 시작해 가열 중에는 기계 시간 6초마다 1 °C씩 오릅니다. 물이 다 빠지면 15 °C로 돌아갑니다.
- **공가열 방지:** 목표 수위에 도달해야 가열합니다.
- **고장 재현:** 급수나 배수가 막히면 수위가 변하지 않습니다. FSM은 실제 고장처럼 **시간 초과**로 문제를 찾습니다.

### 7. 탁도에 따라 헹굼 추가하기: [`adc_if`](rtl/adc_if.v), [`washer_ctrl`](rtl/washer_ctrl.v)

`adc_if`는 50 ms마다 SPI로 값을 읽습니다. 클럭은 500 kHz, 한 프레임은 16클럭입니다. 보드에서는 CdS를 가리면 ADC 값이 작아집니다(밝을 때 약 240 = 93%, 가리면 약 147 = 57%). 값은 뒤집지 않고 그대로 쓰며, **최근 값 4개의 평균**이 기준값(`TH = 193`, 약 75%)보다 **낮으면** 물이 탁하다고 판단합니다. 전원을 켠 직후에는 평균을 255(밝음)로 시작해 잠깐 탁하다고 잘못 판단하지 않게 했습니다. 주변 밝기가 달라지면 기준값을 다시 맞춰야 합니다.

```verilog
assign rinse_tot = rinse_set + extra;
wire last_rinse = ({1'b0, rinse_done} + 4'd1 == rinse_tot);
assign add_rinse = last_rinse && turbid && (extra != 2'd2);
```

추가한 횟수는 `extra`에 따로 저장하므로 **사용자가 설정한 헹굼 횟수는 바뀌지 않습니다.** 헹굼을 추가하면 전체 남은 시간도 늘어납니다.

### 8. 드럼 회전과 쏠림 처리: [`drum_drv`](rtl/drum_drv.v)

스텝모터는 한 번에 코일 하나를 켜는 **1상 여자 방식**입니다. 방향에 따라 4비트 값을 왼쪽이나 오른쪽으로 순환시키고, 멈출 때는 코일을 모두 끕니다.

| 동작 | 회전 패턴 | 속도 |
|---|---|:-:|
| 세탁·헹굼 | 정회전 3초 → 정지 1초 → 역회전 3초 → 정지 1초 | 100 pps |
| 울·섬세 | 정회전 1.5초 → 정지 2초 → 역회전 1.5초 → 정지 2초 | 75 pps |
| 빨래 풀기 | 정회전 2초 → 정지 2초 → 역회전 2초 → 정지 2초 | 50 pps |
| 재배치 | 정회전 1초 ↔ 역회전 1초 | 50 pps |
| 탈수 | 한 방향으로 0.2초마다 한 단계씩 가속 | 50 pps에서 시작해 약 150 / 중 250 / 강 350 pps까지 |

`pps`는 1초에 움직이는 스텝 수입니다. 목표 속도까지 가속하는 동안 `ramping`이 1이 되고, FSM은 **이때만** 쏠림을 확인합니다.

```verilog
S_SPIN: if (ramping && unbal && !spin_weak && bal_try != 2'd3) next_state = S_BAL;
        else if (stg_zero) next_state = S_STOP;
```

재배치하는 동안에는 탈수의 남은 시간이 줄지 않습니다. 세 번 재배치한 뒤에도 가속 중 쏠림이 감지되면 `spin_weak`를 켜서 약한 속도로 낮춥니다.

### 9. 화면에 표시하기: [`lcd_fmt`](rtl/lcd_fmt.v), [`lcd_drv`](rtl/lcd_drv.v), [`seg8_scan`](rtl/seg8_scan.v)

LCD는 **문구를 만드는 부분**과 **신호를 보내는 부분**으로 나눴습니다.

- **`lcd_fmt`:** 현재 상태에 맞춰 16글자씩 두 줄을 만듭니다. 2행에는 **짧은 안내 → 오류 해결 방법 → 경고 → 기본 정보** 순으로 우선 표시합니다. 경고는 기본 정보와 번갈아 나옵니다.
- **`lcd_drv`:** HD44780 호환 LCD를 초기화하고 두 줄을 반복해서 씁니다. LCD의 busy flag를 읽지 않고 정해진 시간만큼 기다립니다.
- **`seg8_scan`:** 1 ms마다 한 자리씩 켭니다. 8자리 전체를 초당 125번 반복하므로 모두 켜져 있는 것처럼 보입니다.
- **`bin2bcd`:** Double Dabble 방식으로 이진수를 십진수의 각 자리로 바꿉니다.

Verilog 문자열은 정해진 길이를 넘으면 **앞 글자가 잘립니다.** 이를 막기 위해 [`lcd_width_check.py`](sim/lcd_width_check.py)로 LCD 문구가 16글자인지 검사합니다.

### 10. 문 잠금, 소리, 전압계: [`lock_drv`](rtl/lock_drv.v), [`buzzer`](rtl/buzzer.v), [`dac_if`](rtl/dac_if.v)

- **문 잠금:** 20 ms마다 서보모터에 펄스를 보냅니다. 폭은 풀림이 0.7 ms, 잠김이 1.5 ms이며, 주기가 끝날 때만 바꿔서 펄스가 중간에 잘리지 않게 합니다.
- **소리:** 음 높이와 길이를 표에서 차례로 읽습니다. 우선순위는 **오류 경보 → 완료 → 시작 → 거부 → 알림 → 키음**입니다. 오류 경보 중에도 거부음은 잠깐 들리고, 그 뒤 경보가 다시 울립니다.
- **전압계:** 10 ms마다 DAC에 수위를 보냅니다. 막대는 **10칸 = 100%** 인 절대값이며, 화면의 %를 10으로 나눠 **내림**한 값만큼 칸을 켭니다(예: 46%는 4칸, 50~59%는 0~4번의 5칸, 66%는 6칸). 10칸이 모두 켜지기 시작하는 DAC 값은 보드에서 본 결과로 약 65(`FS`)로 잡았고, 각 칸 구간의 가운데 값을 보냅니다. 칸 수는 보드에서 다시 확인해야 합니다. 전압계가 A와 B 중 어느 채널에 연결돼 있어도 동작하도록 두 채널에 번갈아 씁니다.

## 모듈 목록

| 분류 | 파일 | 역할 |
|---|---|---|
| 최상위 | [`washer_top.v`](rtl/washer_top.v) | 시연용 전체 회로 |
| | [`board_test_top.v`](rtl/board_test_top.v) | 주 FSM 없이 장치를 하나씩 점검하는 회로. 같은 핀 설정 사용 |
| 공통 | [`washer_defs.vh`](rtl/washer_defs.vh) | 상태, 드럼 모드, 오류·안내·경고 코드 |
| | [`tick_gen.v`](rtl/tick_gen.v) | 시간 신호와 깜박임 신호 |
| | [`bin2bcd.v`](rtl/bin2bcd.v) | 8비트 이진수를 BCD 세 자리로 변환 |
| 입력 | [`key_in.v`](rtl/key_in.v) | 키패드 읽기 (개별 핀 / 행렬) |
| | [`in_cond.v`](rtl/in_cond.v) | 동기화, 디바운스, 상승 엣지 감지 |
| | [`key_enc.v`](rtl/key_enc.v) | 키 12개를 번호로 변환 |
| | [`adc_if.v`](rtl/adc_if.v) | CdS 값 읽기, 평균 계산, 탁도 판단 |
| 제어 | [`washer_ctrl.v`](rtl/washer_ctrl.v) | 주 FSM, 설정, 시간, 예외 처리 |
| | [`course_rom.v`](rtl/course_rom.v) | 코스별 기본값 |
| | [`plant_model.v`](rtl/plant_model.v) | 가상 수위와 수온 |
| 구동 | [`drum_drv.v`](rtl/drum_drv.v) | 스텝모터 회전 패턴과 가속 |
| | [`lock_drv.v`](rtl/lock_drv.v) | 서보모터 PWM |
| | [`buzzer.v`](rtl/buzzer.v) | 효과음, 멜로디, 경보 |
| | [`dac_if.v`](rtl/dac_if.v) | 전압계용 DAC 출력 |
| 표시 | [`lcd_fmt.v`](rtl/lcd_fmt.v), [`lcd_drv.v`](rtl/lcd_drv.v) | LCD 문구 생성, LCD 구동 |
| | [`seg_fmt.v`](rtl/seg_fmt.v), [`seg8_scan.v`](rtl/seg8_scan.v), [`seg_dec.v`](rtl/seg_dec.v) | 7-segment 표시 내용, 자리 스캔, 글자 모양 |
| | [`led_status.v`](rtl/led_status.v) | 진행 LED와 Full Color LED |

```text
├─ rtl/       Verilog 소스
├─ sim/       테스트벤치와 LCD 문구 검사
├─ xdc/       핀과 타이밍 설정
├─ bit/       보드에 올릴 비트스트림
├─ docs/      실습 시나리오
└─ build.tcl  Vivado 빌드 스크립트
```

## 시뮬레이션

Icarus Verilog와 Python 3이 필요합니다. 저장소 폴더에서 실행합니다.

```sh
sh sim/run.sh
```

| 테스트 | 확인하는 내용 | 결과 |
|---|---|---|
| [`tb_units.v`](sim/tb_units.v) | 입력 정리, BCD 변환, 서보·스텝모터, LCD·ADC 신호 | 통과 |
| [`tb_washer.v`](sim/tb_washer.v) | 정상 코스, 일시정지·취소, 문 열림, 급수·배수 문제, 탁도, 쏠림 등 | 검사 76개 통과 |
| [`tb_board.v`](sim/tb_board.v) | 점검용 회로, 행렬 키패드의 키 1~12 | 통과 |
| [`lcd_width_check.py`](sim/lcd_width_check.py) | LCD 문구의 길이 | 문구 42개 통과 |

전체 시나리오 테스트에서는 시간을 줄이기 위해 `CLK_HZ`를 1000으로 낮춰 **1클럭을 1 ms로** 계산합니다. LCD와 ADC는 테스트벤치에 만든 모델로 확인하므로 **실제 부품에서도 확인해야 합니다.**

아래는 표준 코스를 빠른 시연으로 실행한 결과의 일부입니다. 왼쪽은 실제 시간입니다.

```text
     598 ms  FILL    |FILL  00%  02:50|  |TOTAL LEFT 42:00|
    3314 ms  HEAT    |HEAT  15C  02:30|  |TOTAL LEFT 39:10|
    5714 ms  WASH    |WASH       12:00|  |TOTAL LEFT 36:40|
   20866 ms  RINSE   |RINSE 1/2  04:00|  |TOTAL LEFT 20:53|
   51018 ms  SPIN    |SPIN LV3   07:00|  |TOTAL LEFT 07:00|
   59732 ms  UNLOCK  |DOOR UNLOCK     |  |TOTAL LEFT 00:00|
```

## Vivado 빌드와 보드에 올리기

### 빌드

Spartan-7을 지원하는 Vivado가 필요합니다. **Vivado 2020.1**에서 빌드를 확인했습니다. 윈도우에서는 `C:\work\TermProject`처럼 **한글과 특수문자가 없는 경로**를 사용하세요.

`vivado` 명령을 쓸 수 있는 터미널에서 실행합니다.

```sh
vivado -mode batch -source build.tcl -tclargs board_test_top 0
vivado -mode batch -source build.tcl -tclargs washer_top 0
```

Vivado의 Tcl Console에서는 이렇게 실행합니다.

```tcl
cd C:/work/TermProject
set argv {washer_top 0}
source build.tcl
```

첫 번째 값은 최상위 모듈, 두 번째 값은 `KEY_MODE`입니다. [`build.tcl`](build.tcl)은 프로젝트 생성부터 비트스트림과 리포트 생성까지 처리합니다. 같은 설정으로 다시 실행하면 `vivado/` 안의 해당 프로젝트를 **새로 만듭니다.** 비트스트림과 리포트는 `bit/`에 저장됩니다.

### 빌드 결과

Vivado 2020.1, `KEY_MODE=0` 기준입니다.

| 항목 | `board_test_top` | `washer_top` |
|---|:-:|:-:|
| LUT | 557 (1.16%) | 1,644 (3.43%) |
| 레지스터 | 403 (0.42%) | 589 (0.61%) |
| 래치 | 0 | 0 |
| setup 여유 (WNS) | 989.101 ns | 984.511 ns |
| hold 여유 (WHS) | 0.089 ns | 0.112 ns |
| 합성 오류 / 경고 | 0 / 0 | 0 / 0 |
| DRC 오류 / 경고 | 0 / 12 | 0 / 12 |

- **타이밍:** 설정한 타이밍 조건을 모두 만족합니다. 출력 지연 조건은 설정하지 않았고, 클럭을 뺀 입력은 분석에서 제외했습니다. **외부 장치와의 타이밍은 보드에서 확인해야 합니다.**
- **DRC 경고 12개:** 모두 `key` 핀의 `RPBF-3`입니다. 두 키패드 방식을 지원하려고 핀을 `inout`으로 선언했지만, `KEY_MODE=0`에서는 입력으로만 쓰기 때문에 나오는 경고입니다.

### 보드에 올리기

1. `FPGA_CLK1`을 **1 MHz**로 맞추고 DIP을 모두 끕니다. `KEY_MODE=0`에서는 KEYPAD/PUSH 스위치(SW4)를 **OFF**로, 소리를 쓰려면 `PIEZO ENABLE`을 **ON**으로 둡니다.
2. Vivado에서 **Open Hardware Manager → Open target → Auto Connect → Program Device**를 선택합니다.
3. [`board_test_top_k0.bit`](bit/board_test_top_k0.bit)를 먼저 올리고 **DIP8을 켜서** 장치를 점검합니다.
4. 필요한 값을 고쳤다면 다시 빌드합니다. DIP을 모두 끄고 `washer_top`의 비트스트림을 올립니다. 고친 내용이 없다면 [`washer_top_k0.bit`](bit/washer_top_k0.bit)를 사용합니다.
5. **DIP8을 켭니다.** LCD에 `READY  STANDARD`가 나오면 `#`으로 시작합니다. 빠르게 시연하려면 DIP5도 켭니다.

이 방법으로 올린 회로는 보드의 전원을 끄면 지워집니다.

### 장치 점검용 회로의 조작 방법

| 조작 | `board_test_top`의 동작 |
|---|---|
| DIP1~7 | 같은 번호의 LED 켜기 (LED8은 리셋과 관계없이 켜짐) |
| DIP1~3 | 드럼 모드 선택. DIP1이 가장 낮은 비트 (0 정지, 1 풀기, 2 세탁, 3 섬세, 4 탈수, 5 재배치) |
| DIP4~5 | 탈수 세기 선택 |
| DIP6 | 서보모터 잠김 / 풀림 |
| DIP7 | 8자리 7-segment에 ADC 값 표시 |
| 키패드 | 키음을 내고 7-segment와 LCD에 키 번호 표시 |
| 키 1~4를 누르고 있기 | Full Color LED를 빨강 / 초록 / 파랑 / 흰색으로 켜기 |
| CdS 가리기 | 센서 값에 따라 전압계 막대가 움직임 |

### 윈도우에서 한글 주석이 깨질 때

소스는 **UTF-8**로 저장돼 있습니다. 한글 윈도우의 Vivado 2020.1 편집기에서는 주석이 깨져 보일 수 있지만 **회로에는 영향이 없습니다.** VS Code에서 UTF-8로 열어 확인하고, 깨져 보이는 상태로 저장하지 마세요. Vivado에서 보려고 CP949로 바꾼 파일은 저장소에 커밋하지 마세요.

## 보드에서 맞출 값

아래 값은 사용하는 부품이나 연결 방식에 따라 바꿔야 할 수 있습니다. ADC는 AD7478, DAC는 AD7302 형식이라고 **가정했으며**, 보드의 실제 부품은 아직 확인하지 않았습니다.

| 증상이나 확인할 점 | 바꿀 곳 |
|---|---|
| 키 6~12가 제대로 입력되지 않음 | 행렬 방식인지 확인하고 `KEY_MODE=1`로 다시 빌드 |
| `*`, `0`, `#`의 순서만 다름 (`KEY_MODE=0`) | [`washer_top.xdc`](xdc/washer_top.xdc)의 `key[9]`~`key[11]` 핀 |
| 행렬 방식에서 키가 전혀 입력되지 않음 | [`key_in.v`](rtl/key_in.v)의 `ACT`를 0으로 바꾸고, XDC의 `key[9]`~`key[11]`에 풀업 추가 |
| 빠른 탈수에서 모터가 떨거나 멈춤 | [`drum_drv.v`](rtl/drum_drv.v)의 `P5`~`P7`을 늘림 (`CLK_HZ / 350`의 350 같은 나누는 수를 줄임) |
| 서보모터의 방향이나 각도가 다름 | [`lock_drv.v`](rtl/lock_drv.v)의 `OPEN_US`, `LOCK_US` |
| CdS에 따른 탁도 판단이 맞지 않음 | [`adc_if.v`](rtl/adc_if.v)의 `TH` (밝을 때 값과 가렸을 때 값의 가운데로) |
| ADC 값이 바뀌지 않거나 비트가 밀림 | [`adc_if.v`](rtl/adc_if.v)의 `USE_DOUT`, `DATA_LSB` |
| 8자리 7-segment가 반전됨 | [`seg8_scan.v`](rtl/seg8_scan.v)의 `SEG_ON`, `DIG_ON` |
| 전압계 막대가 너무 일찍 차거나 끝까지 차지 않음 | [`dac_if.v`](rtl/dac_if.v)의 `FS` (일찍 차면 줄이고, 덜 차면 늘림) |
| LCD 글자가 깨짐 | [`lcd_drv.v`](rtl/lcd_drv.v)의 `T_CHR`, `T_INI` (아무것도 안 보이면 명암부터 조절) |

## 개발 과정

### 1. 시나리오 정하기

목표는 실습에서 따로 다룬 장치(키패드, LCD, 7-segment, 스텝모터, 서보모터, Piezo, Full Color LED, ADC(Analog-to-Digital Converter)·DAC(Digital-to-Analog Converter))를 **하나의 제품 제어기**로 묶는 것이었습니다. 일상에서 순서와 예외가 분명한 기계로 드럼 세탁기를 골랐습니다.

| 질문 | 정한 내용 |
|---|---|
| 정상 흐름 | 문 잠금 → 급수 → 가열 → 세탁 → 배수 → 헹굼(× n) → 빨래 풀기 → 탈수 → 정지 → 잠금 해제 → 완료 |
| 사용자가 바꿀 수 있는 것 | 코스 5개, 헹굼 횟수, 탈수 세기, 수온, 예약 |
| 실제 세탁기에서 생기는 예외 | 문 열림, 물이 안 들어옴, 물이 안 빠짐, 세탁물 쏠림, 탁한 헹굼물, 일시정지·취소, 어린이 보호 |
| 보드에 없는 것 | 물, 히터, 수위·문·쏠림 센서 → DIP 스위치와 FPGA 안의 가상 세탁조(`plant_model`)로 대신 |
| 시연 시간 | 42분짜리 코스를 발표 시간에 보여 줄 수 없음 → DIP5로 기계 시간만 약 60배 빠르게 |

예외마다 "**무엇을 보고 알아채고, 무엇을 멈추고, 어떻게 이어서 하는가**"를 먼저 표로 정한 뒤 상태를 설계했습니다. 예를 들어 급수 고장은 수위 센서가 없으므로 실제 세탁기처럼 **시간 초과**로 알아채고, 원인을 없애기 전에는 `#`을 눌러도 재개하지 않도록 했습니다.

### 2. 구조 설계

1. **FSM(Finite State Machine) 상태 정하기:** 정상 흐름 16개와 예외 처리용 `PAUSE`·`ERR`·`CANCEL`을 더해 20개 상태로 정했습니다. 진행 중인 상태(`FILL`~`BAL`)는 번호를 이어 붙여 `running` 비교 하나로 공통 예외를 처리합니다.
2. **멈춘 곳에서 이어서 하기:** 일시정지·오류 때 상태를 `resume_state`에 저장하고, 단계 남은 시간은 멈춘 동안 그대로 둡니다.
3. **제어와 장치 신호 나누기:** FSM은 `fill_en`, `drum_mode`, `lock` 같은 명령만 내고, 펄스·PWM(Pulse Width Modulation)·SPI(Serial Peripheral Interface) 신호는 장치별 드라이버가 만듭니다. 그래서 모터나 화면을 바꿔도 FSM은 건드리지 않습니다.
4. **클럭 하나:** 1 MHz 클럭 하나만 쓰고, 느린 동작은 1클럭짜리 enable 펄스(`tick_1k`, `tick_1s`, `tick_m`)로 만들었습니다.
5. **두 개의 최상위:** 장치를 하나씩 점검하는 `board_test_top`과 시연용 `washer_top`이 같은 핀 설정을 씁니다. 보드에서 장치가 안 될 때 FSM 문제인지 배선 문제인지 나눠 볼 수 있습니다.

### 3. 구현과 시뮬레이션

하위 모듈 19개와 최상위 2개를 작성한 뒤, 세 단계로 검사했습니다.

| 단계 | 내용 |
|---|---|
| 모듈 단위 | `tb_units.v`: 디바운스, BCD(Binary-Coded Decimal) 변환, 서보·스텝모터 파형, LCD·ADC 신호 순서 |
| 전체 시나리오 | `tb_washer.v`: S1~S18, 76개 검사. 실습 시나리오의 모든 상황을 같은 번호로 검사 |
| LCD 문구 | `lcd_width_check.py`: 문구 42개가 모두 16글자인지 |
| 엄격 검사 | Verilator lint, Yosys 합성으로 래치·다중 구동이 없는지, XDC(Xilinx Design Constraints) 핀 98개를 보드 핀표와 자동 대조 |

시뮬레이션에서 찾아 고친 버그입니다.

| 증상 | 원인 | 수정 |
|---|---|---|
| LCD `CANCEL 66%`가 `ANCEL 66%`로 보임 | 문구가 17글자라 Verilog가 앞 글자를 말없이 자름 | 문구를 16글자로 줄이고 길이 검사 스크립트 추가 |
| 빠른 시연에서 탈수 전에 전체 남은 시간이 00:00 | 실제 시간으로 도는 풀기(16초) 동안 기계 초마다 줄여 약 16분이 빠짐 | 실제 시간 단계에서는 실제 1초마다 줄이고, 탈수에 들어갈 때 탈수 시간으로 맞춤 |
| 오류를 해결한 뒤에도 `!FIX CAUSE FIRST`가 2초 남음 | 안내 타이머가 상태와 관계없이 흐름 | 오류 상태에서 나갈 때 안내를 지움 |

### 4. Vivado 빌드

Vivado 2020.1 배치 모드로 [`build.tcl`](build.tcl)을 실행해 프로젝트 생성, 합성, 구현, 비트스트림, 리포트까지 한 번에 만듭니다. 합성이나 구현에 실패하면 멈추고, 끝나면 래치가 있는지와 가장 나쁜 setup 여유를 출력해 바로 확인할 수 있습니다. 결과는 [빌드 결과](#빌드-결과)에 있습니다.

### 5. 보드에서 확인하고 고친 것

보드에 올려 보며 시뮬레이션만으로는 알 수 없던 부분을 고쳤습니다. 고칠 때마다 시뮬레이션을 다시 통과시킨 뒤 PR(Pull Request)로 올리고 검토해 merge했습니다.

| PR | 보드에서 본 것 | 원인 | 수정 |
|:-:|---|---|---|
| [#1](https://github.com/blackest21/LogicalCircuitTermProject/pull/1) | 아무것도 안 했는데 탁도가 93%로 계속 탁함 | 이 보드는 CdS를 가리면 ADC 값이 **작아짐**(밝을 때 약 240, 가리면 약 147) | 값을 뒤집고 기준값을 두 값의 가운데로 |
| [#2](https://github.com/blackest21/LogicalCircuitTermProject/pull/2) | 수위 25%인데 전압계 막대가 꽉 참 | DAC 전체 범위가 전압계 눈금보다 큼 | 막대를 10칸 = 100% 절대값으로, 10칸이 차는 DAC 값 `FS = 65` |
| [#3](https://github.com/blackest21/LogicalCircuitTermProject/pull/3) | — | 저장소의 비트스트림이 수정 전 버전 | 두 최상위를 다시 빌드 |
| [#4](https://github.com/blackest21/LogicalCircuitTermProject/pull/4) | 수위 66%에서 막대 7칸 | 칸 수를 올림으로 계산 | **내림**으로 변경 (66% → 6칸) |
| [#5](https://github.com/blackest21/LogicalCircuitTermProject/pull/5) | 밝은 곳에서 07, 가리면 올라가는 표시가 헷갈림 | #1에서 값을 뒤집었기 때문 | 뒤집기를 없애고 **CdS 값이 기준(`TH = 193`, 약 75%)보다 낮으면 탁함**으로 단순화 |

키패드는 보드의 SW4를 OFF(PUSH SWITCH)로 두어야 `KEY_MODE=0` 비트스트림에서 입력됩니다. 처음에 SW4를 ON으로 두어 키가 안 먹었던 것이 이 때문이었습니다.

### 6. 진행 현황

| 항목 | 상태 |
|---|---|
| 시나리오와 구조 설계 | 완료 |
| RTL(Register Transfer Level) 작성 | 완료 (Verilog 파일 21개 + 공통 헤더) |
| 시뮬레이션 | 완료 (모듈 단위, 시나리오 76개, LCD 문구 42개 통과) |
| Vivado 비트스트림 | 완료 (두 최상위, 래치 0, 타이밍 만족) |
| 보드: 키패드, LCD, CdS 읽기 | 확인 |
| 보드: 탁함 판정, 수위 막대 내림 | 고친 비트스트림으로 다시 확인할 차례 |
| 보드: 드럼, 서보, 소리, DIP 시나리오 전체 | [실습 시나리오](docs/SCENARIO.md) 순서대로 확인할 차례 |
| 키패드 `1`·`2`·`3`과 `*`·`0`·`#` 위치 | 다시 확인 중. 바뀌어 있으면 XDC 핀만 고침 |
