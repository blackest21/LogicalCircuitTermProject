// 8비트 이진수 -> BCD 3자리 (Double Dabble, shift-add-3, 조합회로)
module bin2bcd(bin, bcd);
input [7:0] bin;                            // 바꿀 이진수(0~255)
output reg [11:0] bcd;   // {백, 십, 일}

integer i;
always @(*) begin
 bcd = 12'd0;
 for (i = 7; i >= 0; i = i - 1) begin       // 위쪽 비트부터 8번 반복
  if (bcd[3:0]  >= 4'd5) bcd[3:0]  = bcd[3:0]  + 4'd3;  // 일의 자리가 5 이상이면 3을 더한다
  if (bcd[7:4]  >= 4'd5) bcd[7:4]  = bcd[7:4]  + 4'd3;  // 십의 자리
  if (bcd[11:8] >= 4'd5) bcd[11:8] = bcd[11:8] + 4'd3;  // 백의 자리
  bcd = {bcd[10:0], bin[i]};                // 왼쪽으로 밀면서 다음 비트를 넣는다
 end
end

endmodule
