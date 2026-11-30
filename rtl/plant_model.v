// 가상 세탁조: 수위·수온 (실제 센서가 없으므로 FPGA 안에서 계산)
// 기계 1초(tick_m)마다: 급수 +1, 배수 -3, 가열은 6초마다 +1 C
// no_supply(DIP2)=1 이면 물이 안 들어오고, clogged(DIP3)=1 이면 물이 안 빠진다.
module plant_model(clk, rst, tick_m, fill_en, drain_en, heat_en, tgt, no_supply, clogged, lvl, temp);
input clk, rst, tick_m, fill_en, drain_en, heat_en, no_supply, clogged;
input [7:0] tgt;
output reg [7:0] lvl;
output reg [6:0] temp;

reg [2:0] hc;   // 가열 6초 카운터

always @(posedge clk or posedge rst) begin
 if (rst) lvl <= 0;
 else if (tick_m) begin
  if (fill_en && !no_supply && lvl != 8'd255) lvl <= lvl + 1;
  else if (drain_en && !clogged) lvl <= (lvl < 8'd3) ? 8'd0 : lvl - 8'd3;
 end
end

// 히터는 목표 수위까지 물이 찼을 때만 켠다(공가열 방지)
always @(posedge clk or posedge rst) begin
 if (rst) begin temp <= 7'd15; hc <= 0; end
 else if (lvl == 0) begin temp <= 7'd15; hc <= 0; end
 else if (tick_m && heat_en && lvl >= tgt) begin
  if (hc == 3'd5) begin
   hc <= 0;
   if (temp < 7'd95) temp <= temp + 1;
  end
  else hc <= hc + 1;
 end
end

endmodule
