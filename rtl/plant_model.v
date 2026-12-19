// 가상 세탁조: 수위·수온 (실제 센서가 없으므로 FPGA 안에서 계산)
// 기계 1초(tick_m)마다: 급수 +1, 배수 -3, 가열은 6초마다 +1 C
// no_supply(DIP2)=1 이면 물이 안 들어오고, clogged(DIP3)=1 이면 물이 안 빠진다.
module plant_model(clk, rst, tick_m, fill_en, drain_en, heat_en, tgt, no_supply, clogged, lvl, temp);
input clk, rst, tick_m, fill_en, drain_en, heat_en, no_supply, clogged;  // 급수·배수·가열은 washer_ctrl의 명령, no_supply와 clogged는 DIP2와 DIP3
input [7:0] tgt;                            // 목표 수위
output reg [7:0] lvl;                       // 현재 수위(0~255 = 0~100%)
output reg [6:0] temp;                      // 현재 수온

reg [2:0] hc;   // 가열 6초 카운터

always @(posedge clk or posedge rst) begin
 if (rst) lvl <= 0;
 else if (tick_m) begin                     // 기계 시간 1초마다 한 번 계산
  if (fill_en && !no_supply && lvl != 8'd255) lvl <= lvl + 1;  // 급수: +1. 수도가 잠겼거나 가득 차면 그대로
  else if (drain_en && !clogged) lvl <= (lvl < 8'd3) ? 8'd0 : lvl - 8'd3;  // 배수: -3. 막혔으면 그대로, 3보다 적으면 0으로
 end
end

// 히터는 목표 수위까지 물이 찼을 때만 켠다(공가열 방지)
always @(posedge clk or posedge rst) begin
 if (rst) begin temp <= 7'd15; hc <= 0; end  // 처음 수온은 15도
 else if (lvl == 0) begin temp <= 7'd15; hc <= 0; end  // 물이 다 빠지면 15도로 되돌린다
 else if (tick_m && heat_en && lvl >= tgt) begin  // 목표 수위까지 찬 뒤에만 가열
  if (hc == 3'd5) begin                     // 6초(0~5)마다 1도
   hc <= 0;
   if (temp < 7'd95) temp <= temp + 1;      // 95도를 넘지 않는다
  end
  else hc <= hc + 1;                        // 6초를 센다
 end
end

endmodule
