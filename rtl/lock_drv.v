// 문 잠금 서보: 9주차 servo_control을 1 MHz용으로 바꿈
// 프레임 20 ms, 풀림 0.7 ms(0도), 잠김 1.5 ms(90도). 각도는 프레임 경계에서만 바꾼다.
module lock_drv(clk, rst, lock, servo);
input clk, rst, lock;
output servo;

parameter CLK_HZ  = 1000000;
parameter OPEN_US = 700;      // 방향이 반대면 OPEN_US/LOCK_US를 바꾼다(0.7~2.3 ms)
parameter LOCK_US = 1500;                   // 잠김 위치의 펄스 폭 1.5 ms
localparam FRAME  = CLK_HZ / 50;            // 한 프레임 = 20 ms
localparam P_OPEN = CLK_HZ / 1000 * OPEN_US / 1000;  // 풀림 펄스의 클럭 수
localparam P_LOCK = CLK_HZ / 1000 * LOCK_US / 1000;  // 잠김 펄스의 클럭 수

reg [19:0] fc, pw;                          // 프레임 카운터, 지금 펄스 폭

always @(posedge clk or posedge rst) begin
 if (rst) fc <= 0;
 else if (fc == FRAME - 1) fc <= 0;
 else fc <= fc + 1;
end

always @(posedge clk or posedge rst) begin
 if (rst) pw <= P_OPEN;
 else if (fc == FRAME - 1) pw <= (lock) ? P_LOCK : P_OPEN;  // 프레임이 끝날 때만 각도를 바꾼다
end

assign servo = !rst && (fc < pw);           // 프레임 앞부분 pw만큼만 1(PWM)

endmodule
