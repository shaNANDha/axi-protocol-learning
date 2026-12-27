
`timescale 1ns/1ps

module tb_axi4_master;

// Clock and reset
reg ACLK;
reg ARESETN;

// Clock is 10 ns
initial begin
    ACLK = 0;
    forever #5 ACLK = ~ACLK;
end

// Master command signals

reg         start_write;
reg         start_read;
reg [31:0]  address;
reg [31:0]  write_data;

wire        busy;
wire        done;
wire [31:0] read_data;

// AXI write address channel

wire [31:0] M_AXI_AWADDR;
wire [7:0]  M_AXI_AWLEN;
wire [2:0]  M_AXI_AWSIZE;
wire [1:0]  M_AXI_AWBURST;
wire        M_AXI_AWVALID;
reg         M_AXI_AWREADY;

// AXI write data channel

wire [31:0] M_AXI_WDATA;
wire [3:0]  M_AXI_WSTRB;
wire        M_AXI_WLAST;
wire        M_AXI_WVALID;
reg         M_AXI_WREADY;

// AXI write response channel

reg [1:0]   M_AXI_BRESP;
reg         M_AXI_BVALID;
wire        M_AXI_BREADY;

// AXI read address channel-

wire [31:0] M_AXI_ARADDR;
wire [7:0]  M_AXI_ARLEN;
wire [2:0]  M_AXI_ARSIZE;
wire [1:0]  M_AXI_ARBURST;
wire        M_AXI_ARVALID;
reg         M_AXI_ARREADY;

// AXI read data channel
reg [31:0]  M_AXI_RDATA;
reg [1:0]   M_AXI_RRESP;
reg         M_AXI_RLAST;
reg         M_AXI_RVALID;
wire        M_AXI_RREADY;

// Instantiate the AXI master

axi4_master DUT (
    .ACLK(ACLK),
    .ARESETN(ARESETN),

    .start_write(start_write),
    .start_read(start_read),
    .address(address),
    .write_data(write_data),

    .busy(busy),
    .done(done),
    .read_data(read_data),

    .M_AXI_AWADDR(M_AXI_AWADDR),
    .M_AXI_AWLEN(M_AXI_AWLEN),
    .M_AXI_AWSIZE(M_AXI_AWSIZE),
    .M_AXI_AWBURST(M_AXI_AWBURST),
    .M_AXI_AWVALID(M_AXI_AWVALID),
    .M_AXI_AWREADY(M_AXI_AWREADY),

    .M_AXI_WDATA(M_AXI_WDATA),
    .M_AXI_WSTRB(M_AXI_WSTRB),
    .M_AXI_WLAST(M_AXI_WLAST),
    .M_AXI_WVALID(M_AXI_WVALID),
    .M_AXI_WREADY(M_AXI_WREADY),

    .M_AXI_BRESP(M_AXI_BRESP),
    .M_AXI_BVALID(M_AXI_BVALID),
    .M_AXI_BREADY(M_AXI_BREADY),

    .M_AXI_ARADDR(M_AXI_ARADDR),
    .M_AXI_ARLEN(M_AXI_ARLEN),
    .M_AXI_ARSIZE(M_AXI_ARSIZE),
    .M_AXI_ARBURST(M_AXI_ARBURST),
    .M_AXI_ARVALID(M_AXI_ARVALID),
    .M_AXI_ARREADY(M_AXI_ARREADY),

    .M_AXI_RDATA(M_AXI_RDATA),
    .M_AXI_RRESP(M_AXI_RRESP),
    .M_AXI_RLAST(M_AXI_RLAST),
    .M_AXI_RVALID(M_AXI_RVALID),
    .M_AXI_RREADY(M_AXI_RREADY)
);

// Simple memory for the slave

reg [31:0] memory [0:15];

reg [31:0] saved_write_address;
reg [31:0] saved_read_address;

integer i;
// Slave model

reg [2:0] b_delay;
reg [2:0] r_delay;

reg b_pending;
reg r_pending;

always @(posedge ACLK) begin

    if (!ARESETN) begin

        M_AXI_AWREADY <= 1'b0;
        M_AXI_WREADY  <= 1'b0;
        M_AXI_BVALID  <= 1'b0;
        M_AXI_BRESP   <= 2'b00;

        M_AXI_ARREADY <= 1'b0;
        M_AXI_RVALID  <= 1'b0;
        M_AXI_RRESP   <= 2'b00;
        M_AXI_RLAST   <= 1'b0;
        M_AXI_RDATA   <= 32'b0;

        saved_write_address <= 32'b0;
        saved_read_address  <= 32'b0;

        b_delay   <= 3'd0;
        r_delay   <= 3'd0;

        b_pending <= 1'b0;
        r_pending <= 1'b0;

    end
    else begin

        // Keep the address and data channels ready
        M_AXI_AWREADY <= 1'b1;
        M_AXI_WREADY  <= 1'b1;
        M_AXI_ARREADY <= 1'b1;

        // Write address handshake

        if (M_AXI_AWVALID && M_AXI_AWREADY) begin

            saved_write_address <= M_AXI_AWADDR;

            $display("Slave received AW address: %h",
                     M_AXI_AWADDR);

        end

        // Write data handshake

        if (M_AXI_WVALID && M_AXI_WREADY) begin

            // Save data into memory
            memory[saved_write_address[5:2]]
                <= M_AXI_WDATA;

            $display("Slave received W data: %h",
                     M_AXI_WDATA);

            // Start write response delay
            b_pending <= 1'b1;
            b_delay   <= 3'd3;

        end

        // Generate write response

        if (b_pending && !M_AXI_BVALID) begin

            if (b_delay > 0) begin
                b_delay <= b_delay - 1'b1;
            end
            else begin

                M_AXI_BVALID <= 1'b1;
                M_AXI_BRESP  <= 2'b00;

                b_pending <= 1'b0;

                $display("Slave sending write response");

            end
        end


        // Master accepted write response
        if (M_AXI_BVALID && M_AXI_BREADY) begin

            M_AXI_BVALID <= 1'b0;

            $display("Write response accepted");

        end

        // Read address handshake

        if (M_AXI_ARVALID && M_AXI_ARREADY) begin

            saved_read_address <= M_AXI_ARADDR;

            // Start read response delay
            r_pending <= 1'b1;
            r_delay   <= 3'd3;

            $display("Slave received AR address: %h",
                     M_AXI_ARADDR);

        end

        // Generate read data

        if (r_pending && !M_AXI_RVALID) begin

            if (r_delay > 0) begin
                r_delay <= r_delay - 1'b1;
            end
            else begin

                M_AXI_RDATA <=
                    memory[saved_read_address[5:2]];

                M_AXI_RVALID <= 1'b1;
                M_AXI_RLAST  <= 1'b1;
                M_AXI_RRESP  <= 2'b00;

                r_pending <= 1'b0;

                $display("Slave sending read data: %h",
                         memory[saved_read_address[5:2]]);

            end
        end


        // Master accepted read data
        if (M_AXI_RVALID && M_AXI_RREADY) begin

            M_AXI_RVALID <= 1'b0;
            M_AXI_RLAST  <= 1'b0;

            $display("Read data accepted");

        end

    end
end


initial begin

    $dumpfile("axi_master.vcd");
    $dumpvars(0, tb_axi4_master);

    // Initial values
    ARESETN    = 1'b0;

    start_write = 1'b0;
    start_read  = 1'b0;

    address    = 32'b0;
    write_data = 32'b0;

    // Initialize memory
    for (i = 0; i < 16; i = i + 1) begin
        memory[i] = 32'b0;
    end


    // Apply reset
    repeat (5) @(negedge ACLK);

    ARESETN = 1'b1;

    $display("--------------------------------");
    $display("Reset completed");
    $display("--------------------------------");


    // Test 1: Write transaction

    @(negedge ACLK);

    address    = 32'h00000004;
    write_data = 32'h12345678;

    start_write = 1'b1;

    @(negedge ACLK);

    start_write = 1'b0;

    $display("Write command started");


    // Wait for write completion
    wait(done == 1'b1);

    $display("Write completed");
    $display("Memory[1] = %h", memory[1]);

    if (memory[1] !== 32'h12345678) begin

        $display("ERROR: Write data mismatch");
        $finish;

    end
    else begin

        $display("PASS: Write test");

    end


    // Wait before starting read
    @(negedge ACLK);

    // Test 2: Read transaction

    address = 32'h00000004;

    start_read = 1'b1;

    @(negedge ACLK);

    start_read = 1'b0;

    $display("Read command started");


    // Wait for read completion
    wait(done == 1'b1);

    $display("Read completed");
    $display("Master read data = %h", read_data);


    if (read_data !== 32'h12345678) begin

        $display("ERROR: Read data mismatch");
        $finish;

    end
    else begin

        $display("PASS: Read test");

    end

    // Final result


    $display("--------------------------------");
    $display("ALL TESTS PASSED");
    $display("--------------------------------");

    #20;
    $finish;

end

// Timeout

initial begin

    #5000;

    $display("ERROR: Simulation timeout");
    $finish;

end

endmodule
