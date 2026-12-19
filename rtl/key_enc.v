// 키 펄스 12개 -> key_code (1~9, 10='*', 11='0', 12='#'), key_hit
// 같은 클럭에 두 키가 오면 번호가 작은 키를 택한다(우선순위 인코더).
module key_enc(kp, key_code, key_hit);
input [11:0] kp;          // kp[0] = KEY01 ... kp[11] = KEY12
output reg [3:0] key_code;                  // 눌린 키 번호
output key_hit;                             // 아무 키나 눌린 순간 1

assign key_hit = |kp;                       // 12개 중 하나라도 1이면 1

always @(*) begin
 casez (kp)                                 // ?는 무엇이든 상관없음. 위에 있는 줄이 먼저다
  12'b???????????1: key_code = 4'd1;
  12'b??????????10: key_code = 4'd2;
  12'b?????????100: key_code = 4'd3;
  12'b????????1000: key_code = 4'd4;
  12'b???????10000: key_code = 4'd5;
  12'b??????100000: key_code = 4'd6;
  12'b?????1000000: key_code = 4'd7;
  12'b????10000000: key_code = 4'd8;
  12'b???100000000: key_code = 4'd9;
  12'b??1000000000: key_code = 4'd10;       // * 키
  12'b?10000000000: key_code = 4'd11;       // 0 키
  12'b100000000000: key_code = 4'd12;       // # 키
  default:          key_code = 4'd0;        // 눌린 키 없음
 endcase
end

endmodule
