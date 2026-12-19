// 문자 코드 -> 7-segment 패턴 {a,b,c,d,e,f,g,dp} (4주차: "01100000" = 1, 1이 켜짐)
// 0~15 16진 숫자(A b C d E F), 16 r, 17 -, 18 빈칸, 19 U
module seg_dec(ch, dp, seg);
input [4:0] ch;
input dp;
output [7:0] seg;

reg [6:0] p;   // a b c d e f g
always @(*) begin
 case (ch)                                  // 7비트는 왼쪽부터 a b c d e f g 획. 1이면 켜짐
  5'd0:  p = 7'b1111110;
  5'd1:  p = 7'b0110000;
  5'd2:  p = 7'b1101101;
  5'd3:  p = 7'b1111001;
  5'd4:  p = 7'b0110011;
  5'd5:  p = 7'b1011011;
  5'd6:  p = 7'b1011111;
  5'd7:  p = 7'b1110000;
  5'd8:  p = 7'b1111111;
  5'd9:  p = 7'b1111011;
  5'd10: p = 7'b1110111;   // A
  5'd11: p = 7'b0011111;   // b
  5'd12: p = 7'b1001110;   // C
  5'd13: p = 7'b0111101;   // d
  5'd14: p = 7'b1001111;   // E
  5'd15: p = 7'b1000111;   // F
  5'd16: p = 7'b0000101;   // r
  5'd17: p = 7'b0000001;   // -
  5'd19: p = 7'b0111110;   // U
  default: p = 7'b0000000; // 빈칸
 endcase
end

assign seg = {p, dp};                       // 마지막 비트는 소수점

endmodule
