`timescale 1ns/1ps

module tb_axi_counter;

    reg         s_axi_aclk;
    reg         s_axi_aresetn;

    reg  [31:0] s_axi_awaddr;
    reg         s_axi_awvalid;
    wire        s_axi_awready;

    reg  [31:0] s_axi_wdata;
    reg  [3:0]  s_axi_wstrb;
    reg         s_axi_wvalid;
    wire        s_axi_wready;

    wire [1:0]  s_axi_bresp;
    wire        s_axi_bvalid;
    reg         s_axi_bready;

    reg  [31:0] s_axi_araddr;
    reg         s_axi_arvalid;
    wire        s_axi_arready;

    reg         s_axi_rready;
    wire [31:0] s_axi_rdata;
    wire [1:0]  s_axi_rresp;
    wire        s_axi_rvalid;

    reg  [31:0] read_data;
    reg  [1:0]  read_resp;
    reg  [1:0]  write_resp;
    reg  [31:0] saved_count;
    reg  [1:0]  saved_bresp;
    reg  [31:0] saved_rdata;
    reg  [1:0]  saved_rresp;

    axi_counter dut (
        .s_axi_aclk    (s_axi_aclk),
        .s_axi_aresetn (s_axi_aresetn),

        .s_axi_awaddr  (s_axi_awaddr),
        .s_axi_awvalid (s_axi_awvalid),
        .s_axi_awready (s_axi_awready),

        .s_axi_wdata   (s_axi_wdata),
        .s_axi_wstrb   (s_axi_wstrb),
        .s_axi_wvalid  (s_axi_wvalid),
        .s_axi_wready  (s_axi_wready),

        .s_axi_bresp   (s_axi_bresp),
        .s_axi_bvalid  (s_axi_bvalid),
        .s_axi_bready  (s_axi_bready),

        .s_axi_araddr  (s_axi_araddr),
        .s_axi_arvalid (s_axi_arvalid),
        .s_axi_arready (s_axi_arready),

        .s_axi_rready  (s_axi_rready),
        .s_axi_rdata   (s_axi_rdata),
        .s_axi_rresp   (s_axi_rresp),
        .s_axi_rvalid  (s_axi_rvalid)
    );

    initial s_axi_aclk = 1'b0;
    always #5 s_axi_aclk = ~s_axi_aclk;

    // Write address and data in either order.
    // w_first = 1 sends W before AW; w_first = 0 sends AW before W.
    // stall_b = 1 holds BREADY low to check response stability.
    task axi_write;
        input [31:0] address;
        input [31:0] data;
        input [3:0]  strobe;
        input        w_first;
        input        stall_b;
        begin
            @(negedge s_axi_aclk);
            s_axi_bready = !stall_b;

            if (w_first) begin
                s_axi_wdata  = data;
                s_axi_wstrb  = strobe;
                s_axi_wvalid = 1'b1;

                while (s_axi_wready !== 1'b1)
                    @(negedge s_axi_aclk);
                @(posedge s_axi_aclk);
                @(negedge s_axi_aclk);
                s_axi_wvalid = 1'b0;

                repeat (2) @(negedge s_axi_aclk);

                s_axi_awaddr  = address;
                s_axi_awvalid = 1'b1;

                while (s_axi_awready !== 1'b1)
                    @(negedge s_axi_aclk);
                @(posedge s_axi_aclk);
                @(negedge s_axi_aclk);
                s_axi_awvalid = 1'b0;
            end
            else begin
                s_axi_awaddr  = address;
                s_axi_awvalid = 1'b1;

                while (s_axi_awready !== 1'b1)
                    @(negedge s_axi_aclk);
                @(posedge s_axi_aclk);
                @(negedge s_axi_aclk);
                s_axi_awvalid = 1'b0;

                repeat (2) @(negedge s_axi_aclk);

                s_axi_wdata  = data;
                s_axi_wstrb  = strobe;
                s_axi_wvalid = 1'b1;

                while (s_axi_wready !== 1'b1)
                    @(negedge s_axi_aclk);
                @(posedge s_axi_aclk);
                @(negedge s_axi_aclk);
                s_axi_wvalid = 1'b0;
            end

            while (s_axi_bvalid !== 1'b1)
                @(negedge s_axi_aclk);

            write_resp = s_axi_bresp;

            if (stall_b) begin
                saved_bresp = s_axi_bresp;

                repeat (3) begin
                    @(posedge s_axi_aclk);
                    #1;
                    if (s_axi_bvalid !== 1'b1 ||
                        s_axi_bresp !== saved_bresp) begin
                        $display("FAIL: B response changed while BREADY was low");
                        $finish;
                    end
                end

                @(negedge s_axi_aclk);
                s_axi_bready = 1'b1;
            end

            // Accept the B response.
            @(posedge s_axi_aclk);
            @(negedge s_axi_aclk);
        end
    endtask

    // Read a register. stall_r = 1 holds RREADY low and checks stability.
    task axi_read;
        input  [31:0] address;
        input         stall_r;
        output [31:0] data;
        output [1:0]  response;
        begin
            @(negedge s_axi_aclk);
            s_axi_rready = !stall_r;
            s_axi_araddr  = address;
            s_axi_arvalid = 1'b1;

            while (s_axi_arready !== 1'b1)
                @(negedge s_axi_aclk);
            @(posedge s_axi_aclk);
            @(negedge s_axi_aclk);
            s_axi_arvalid = 1'b0;

            while (s_axi_rvalid !== 1'b1)
                @(negedge s_axi_aclk);

            data     = s_axi_rdata;
            response = s_axi_rresp;

            if (stall_r) begin
                saved_rdata = s_axi_rdata;
                saved_rresp = s_axi_rresp;

                repeat (3) begin
                    @(posedge s_axi_aclk);
                    #1;
                    if (s_axi_rvalid !== 1'b1 ||
                        s_axi_rdata !== saved_rdata ||
                        s_axi_rresp !== saved_rresp) begin
                        $display("FAIL: R response changed while RREADY was low");
                        $finish;
                    end
                end

                @(negedge s_axi_aclk);
                s_axi_rready = 1'b1;
            end

            // Accept the R response.
            @(posedge s_axi_aclk);
            @(negedge s_axi_aclk);
        end
    endtask

    initial begin
        s_axi_aresetn = 1'b0;

        s_axi_awaddr  = 32'b0;
        s_axi_awvalid = 1'b0;
        s_axi_wdata   = 32'b0;
        s_axi_wstrb   = 4'b0;
        s_axi_wvalid  = 1'b0;
        s_axi_bready  = 1'b1;

        s_axi_araddr  = 32'b0;
        s_axi_arvalid = 1'b0;
        s_axi_rready  = 1'b1;

        read_data   = 32'b0;
        read_resp   = 2'b0;
        write_resp  = 2'b0;
        saved_count = 32'b0;
        saved_bresp = 2'b0;
        saved_rdata = 32'b0;
        saved_rresp = 2'b0;

        // Hardware reset.
        repeat (4) @(negedge s_axi_aclk);
        s_axi_aresetn = 1'b1;
        repeat (2) @(negedge s_axi_aclk);

        // Check reset values.
        axi_read(32'h0000_0004, 1'b0, read_data, read_resp);
        if (read_resp !== 2'b00 || read_data !== 32'b0) begin
            $display("FAIL: CTRL reset value or response is wrong");
            $finish;
        end

        axi_read(32'h0000_0000, 1'b0, read_data, read_resp);
        if (read_resp !== 2'b00 || read_data !== 32'b0) begin
            $display("FAIL: COUNT reset value or response is wrong");
            $finish;
        end

        // Enable counting with W arriving before AW.
        // Also stall the write response for three cycles.
        axi_write(32'h0000_0004, 32'h0000_0001,
                  4'b0001, 1'b1, 1'b1);
        if (write_resp !== 2'b00) begin
            $display("FAIL: CTRL write did not return OKAY");
            $finish;
        end

        repeat (8) @(negedge s_axi_aclk);

        // Disable counting with AW arriving before W.
        axi_write(32'h0000_0004, 32'h0000_0000,
                  4'b0001, 1'b0, 1'b0);

        // Read COUNT while stalling the read response.
        axi_read(32'h0000_0000, 1'b1, read_data, read_resp);
        if (read_resp !== 2'b00 || read_data == 32'b0) begin
            $display("FAIL: counter did not increment while enabled");
            $finish;
        end
        saved_count = read_data;

        // Confirm the disabled counter holds its value.
        repeat (5) @(negedge s_axi_aclk);
        axi_read(32'h0000_0000, 1'b0, read_data, read_resp);
        if (read_resp !== 2'b00 || read_data !== saved_count) begin
            $display("FAIL: counter changed while disabled");
            $finish;
        end

        // A write to byte lane 1 must not change CTRL bit 0.
        axi_write(32'h0000_0004, 32'h0000_0001,
                  4'b0010, 1'b1, 1'b0);
        axi_read(32'h0000_0004, 1'b0, read_data, read_resp);
        if (read_resp !== 2'b00 || read_data !== 32'b0) begin
            $display("FAIL: CTRL changed when byte lane 0 was not enabled");
            $finish;
        end

        // Software reset while counting is disabled.
        axi_write(32'h0000_0004, 32'h0000_0002,
                  4'b0001, 1'b0, 1'b0);
        axi_read(32'h0000_0000, 1'b0, read_data, read_resp);
        if (read_resp !== 2'b00 || read_data !== 32'b0) begin
            $display("FAIL: software reset did not clear the counter");
            $finish;
        end

        // Unsupported write returns DECERR, held stable under B backpressure.
        axi_write(32'h0000_0008, 32'h1234_5678,
                  4'b1111, 1'b0, 1'b1);
        if (write_resp !== 2'b11) begin
            $display("FAIL: unsupported write did not return DECERR");
            $finish;
        end

        // Unsupported read returns DECERR and holds it under R backpressure.
        axi_read(32'h0000_0008, 1'b1, read_data, read_resp);
        if (read_resp !== 2'b11 || read_data !== 32'b0) begin
            $display("FAIL: unsupported read did not return DECERR and zero data");
            $finish;
        end

        // Check that upper address bits are decoded, not ignored.
        axi_read(32'h0001_0000, 1'b0, read_data, read_resp);
        if (read_resp !== 2'b11) begin
            $display("FAIL: address alias was incorrectly accepted");
            $finish;
        end

        $display("PASS: all AXI counter checks passed");
        $finish;
    end

endmodule