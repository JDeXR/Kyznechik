module tb_kuz_round;

  logic i_clk;
  logic [127:0] state_in;
  logic [127:0] i_key;
  logic [127:0] state_out;

  int errors = 0;

  kuz_round dut (
  .state_in  (state_in),
  .i_key     (i_key),
  .i_clk     (i_clk),
  .state_out (state_out)
  );

  initial begin
    i_clk = 0;
    forever #5 i_clk = ~i_clk;
  end

  task automatic chk(
  input string name,
  input logic [127:0] got,
  input logic [127:0] exp
  );
  begin
    if( got !== exp ) begin
      errors++;
      $display("FAIL %-10s got=%032h exp=%032h", name, got, exp);
    end
    else begin
      $display("OK %-10s %032h", name, got);
    end
  end
endtask

initial begin
  state_in = 128'h0;
  i_key    = 128'h0;
  #1;

  state_in = 128'h1122334455667700FFEEDDCCBBAA9988;
  i_key    = 128'h8899AABBCCDDEEFF0011223344556677;

  @( posedge i_clk );
  @( posedge i_clk );
  #1;
  repeat (4) @( posedge i_clk );
  chk(
  "ROUND0",
  state_out,
  128'hE297B686E355B0A1CF4A2F9249140830
  );

  if( errors == 0 )
  $display("PASS");
  else
  $display("FAILED: errors=%0d", errors);

  $stop;
end

endmodule