module tb_kuz_top;

  localparam int CLK_PERIOD = 20;
  localparam int N_BLOCKS   = 128;
  localparam int N_KEYS     = 10;

  localparam logic [31:0] ADDR_RESET       = 32'h04;
  localparam logic [31:0] ADDR_START       = 32'h08;
  localparam logic [31:0] ADDR_STATUS      = 32'h0c;
  localparam logic [31:0] ADDR_ERROR       = 32'h10;
  localparam logic [31:0] ADDR_KEY0        = 32'h14;
  localparam logic [31:0] ADDR_TEXT0       = 32'h34;
  localparam logic [31:0] ADDR_RESULT0     = 32'h44;
  localparam logic [31:0] ADDR_RAM_ADDR    = 32'h54;
  localparam logic [31:0] ADDR_BLOCK_ADDR  = 32'h58;
  localparam logic [31:0] ADDR_BLOCK_COUNT = 32'h5c;

  localparam logic [31:0] CMD_KEY_START   = 32'h1;
  localparam logic [31:0] CMD_BLOCK_START = 32'h2;
  localparam logic [31:0] CMD_FIFO_READ   = 32'h4;
  localparam logic [31:0] CMD_RAM_WRITE   = 32'h8;

  logic clk = 1'b0;
  logic rst = 1'b0;
  always #(CLK_PERIOD / 2) clk = ~clk;
  int cyc = 0;
  always @( posedge clk ) cyc <= cyc + 1;

  avalon_mm_intf #(.ADDR_WIDTH(16)) avs ();

  kuz_top dut (
    .i_clk        ( clk ),
    .i_rst        ( rst ),
    .i_avalon_read               ( avs.read ),
    .i_avalon_write              ( avs.write ),
    .i_avalon_address            ( avs.address ),
    .i_avalon_writedata          ( avs.writedata ),
    .i_avalon_byteenable         ( avs.byteenable ),
    .o_avalon_waitrequest        ( avs.waitrequest ),
    .o_avalon_readdatavalid      ( avs.readdatavalid ),
    .o_avalon_writeresponsevalid ( avs.writeresponsevalid ),
    .o_avalon_readdata           ( avs.readdata ),
    .o_avalon_respons            ( avs.response )
  );

  logic [127:0] blocks [0:N_BLOCKS-1];
  logic [127:0] expected [0:N_BLOCKS-1];
  logic [255:0] master_keys [0:N_KEYS-1];
  logic [127:0] result;
  logic [31:0]  read_word;
  int failures;
  int result_count;
  bit test_passed;

  initial begin
    avs.read       = 1'b0;
    avs.write      = 1'b0;
    avs.address    = '0;
    avs.writedata  = '0;
    avs.byteenable = 4'hf;
    failures       = 0;
    result_count   = 0;
  end

  task automatic bus_write(input logic [31:0] addr, input logic [31:0] data);
    begin
      @( negedge clk );
      avs.address   = addr >> 2;
      avs.writedata = data;
      avs.write     = 1'b1;
      @( posedge clk );
      while( avs.waitrequest ) @( posedge clk );
      #1;
      avs.write = 1'b0;
    end
  endtask

  task automatic bus_read(input logic [31:0] addr, output logic [31:0] data);
    begin
      @( negedge clk );
      avs.address = addr >> 2;
      avs.read    = 1'b1;
      @( posedge clk );
      while( avs.waitrequest ) @( posedge clk );
      #1;
      avs.read = 1'b0;
      while( !avs.readdatavalid ) begin
        @( posedge clk );
        #1;
      end
      data = avs.readdata;
    end
  endtask

  task automatic wait_cycles(input int count);
    repeat( count ) @( posedge clk );
  endtask

  task automatic write_key(input logic [255:0] key_value);
    int i;
    begin
      for( i = 0; i < 8; i = i + 1 )
        bus_write( ADDR_KEY0 + 4 * i, key_value[32 * i +: 32] );
    end
  endtask

  task automatic write_text(input logic [127:0] text_value);
    int i;
    begin
      for( i = 0; i < 4; i = i + 1 )
        bus_write( ADDR_TEXT0 + 4 * i, text_value[32 * i +: 32] );
    end
  endtask

  task automatic read_result(output logic [127:0] result_value);
    int i;
    begin
      result_value = '0;
      for( i = 0; i < 4; i = i + 1 ) begin
        bus_read( ADDR_RESULT0 + 4 * i, read_word );
        result_value[32 * i +: 32] = read_word;
      end
    end
  endtask

  task automatic wait_status(input logic [31:0] mask, input logic [31:0] value);
    int i;
    begin
      for( i = 0; i < 400; i = i + 1 ) begin
        bus_read( ADDR_STATUS, read_word );
        if( ( read_word & mask ) == value )
          return;
      end
      failures = failures + 1;
      $display("FAIL status timeout mask=%08h value=%08h", mask, value);
    end
  endtask

  initial begin
    int key_index;
    int block_index;
    int block_count;

    $readmemh( "blocks_in.hex", blocks );
    $readmemh( "master_keys.hex", master_keys );
    $readmemh( "blocks_out_v7.hex", expected );

    rst = 1'b1;
    wait_cycles( 8 );
    rst = 1'b0;
    wait_cycles( 4 );

    bus_write( ADDR_RESET, 32'h1 );
    wait_cycles( 2 );
    bus_write( ADDR_RESET, 32'h0 );
    bus_write( ADDR_ERROR, 32'hf );

    for( block_index = 0; block_index < N_BLOCKS; block_index = block_index + 1 ) begin
      write_text( blocks[block_index] );
      bus_write( ADDR_RAM_ADDR, block_index );
      bus_write( ADDR_START, CMD_RAM_WRITE );
    end

    block_index = 0;
    for( key_index = 0; key_index < N_KEYS; key_index = key_index + 1 ) begin
      block_count = ( key_index == N_KEYS - 1 ) ? 11 : 13;
      write_key( master_keys[key_index] );
      bus_write( ADDR_START, CMD_KEY_START );
      wait_status( 32'h08, 32'h08 );

      bus_write( ADDR_BLOCK_ADDR, block_index );
      bus_write( ADDR_BLOCK_COUNT, block_count );
      bus_write( ADDR_START, CMD_BLOCK_START );
      wait_status( 32'h04, 32'h04 );

      repeat( block_count ) begin
        bus_write( ADDR_START, CMD_FIFO_READ );
        wait_cycles( 3 );
        read_result( result );
        if( (^result === 1'bx) || result !== expected[result_count] ) begin
          failures = failures + 1;
          $display("FAIL ciphertext key=%0d block=%0d got=%032h expected=%032h",
                   key_index, result_count, result, expected[result_count]);
        end
        result_count = result_count + 1;
      end
      block_index = block_index + block_count;
    end

    bus_read( ADDR_ERROR, read_word );
    if( read_word != 32'd0 ) begin
      failures = failures + 1;
      $display("FAIL ERROR register = %08h", read_word);
    end
    if( result_count != N_BLOCKS ) begin
      failures = failures + 1;
      $display("FAIL result count = %0d, expected %0d", result_count, N_BLOCKS);
    end

    test_passed = ( failures == 0 );
    if( test_passed ) begin
      $display("PASS kuz_top: %0d master keys, %0d encrypted blocks", N_KEYS, result_count);
      $display("PASS distribution: 9 groups x 13 blocks, last group x 11 blocks");
    end else begin
      $display("FAIL kuz_top: %0d failures", failures);
    end
    $stop;
  end

endmodule
