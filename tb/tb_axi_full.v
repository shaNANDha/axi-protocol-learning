`timescale 1ns/1ps

module tb_axi_full_counter;

    reg clk = 0;
    always #5 clk = ~clk;

    reg resetn = 0;

    reg [3:0] awid = 0;
    reg [31:0] awaddr = 0;
    reg [7:0] awlen = 0;
    reg [2:0] awsize = 3'd2;
    reg [1:0] awburst = 2'b01;
    reg awvalid = 0;
    wire awready;

    reg [31:0] wdata = 0;
    reg [3:0] wstrb = 4'hF;
    reg wlast = 1;
    reg wvalid = 0;
    wire wready;

    reg bready = 0;
    wire [3:0] bid;
    wire [1:0] bresp;
    wire bvalid;

    reg [3:0] arid = 0;
    reg [31:0] araddr = 0;
    reg [7:0] arlen = 0;
    reg [2:0] arsize = 3'd2;
    reg [1:0] arburst = 2'b01;
    reg arvalid = 0;
    wire arready;

    reg rready = 0;
    wire [3:0] rid;
    wire [31:0] rdata;
    wire [1:0] rresp;
    wire rlast;
    wire rvalid;

    axi_full_counter dut (
        .s_axi_aclk(clk),
        .s_axi_aresetn(resetn),

        .s_axi_awid(awid),
        .s_axi_awaddr(awaddr),
        .s_axi_awlen(awlen),
        .s_axi_awsize(awsize),
        .s_axi_awburst(awburst),
        .s_axi_awvalid(awvalid),
        .s_axi_awready(awready),

        .s_axi_wdata(wdata),
        .s_axi_wstrb(wstrb),
        .s_axi_wlast(wlast),
        .s_axi_wvalid(wvalid),
        .s_axi_wready(wready),

        .s_axi_bready(bready),
        .s_axi_bid(bid),
        .s_axi_bresp(bresp),
        .s_axi_bvalid(bvalid),

        .s_axi_arid(arid),
        .s_axi_araddr(araddr),
        .s_axi_arlen(arlen),
        .s_axi_arsize(arsize),
        .s_axi_arburst(arburst),
        .s_axi_arvalid(arvalid),
        .s_axi_arready(arready),

        .s_axi_rready(rready),
        .s_axi_rid(rid),
        .s_axi_rdata(rdata),
        .s_axi_rresp(rresp),
        .s_axi_rlast(rlast),
        .s_axi_rvalid(rvalid)
    );

    task wait_clock;
        begin
            @(posedge clk);
            #1;
        end
    endtask

    task axi_write;
        input [31:0] address;
        input [31:0] data;
        input [3:0] id;
        begin
            // Write address.
            @(negedge clk);
            awaddr = address;
            awid = id;
            awlen = 0;
            awsize = 3'd2;
            awburst = 2'b01;
            awvalid = 1;

            while (!awready)
                wait_clock;

            wait_clock;

            @(negedge clk);
            awvalid = 0;

            // Write data.
            wdata = data;
            wstrb = 4'hF;
            wlast = 1;
            wvalid = 1;

            while (!wready)
                wait_clock;

            wait_clock;

            @(negedge clk);
            wvalid = 0;

            // Write response.
            wait (bvalid == 1);
            #1;
            if (bid !== id || bresp !== 2'b00)
                $fatal(1, "Write response error: BID=%h BRESP=%b", bid, bresp);

            bready = 1;
            wait_clock;

            @(negedge clk);
            bready = 0;
        end
    endtask

    task axi_read_check;
        input [31:0] address;
        input [3:0] id;
        input [31:0] expected_data;
        begin
            // Read address.
            @(negedge clk);
            araddr = address;
            arid = id;
            arlen = 0;
            arsize = 3'd2;
            arburst = 2'b01;
            arvalid = 1;

            while (!arready)
                wait_clock;

            wait_clock;

            @(negedge clk);
            arvalid = 0;

            // Read response.
            wait (rvalid == 1);
            #1;
            if (rid !== id ||
                rdata !== expected_data ||
                rresp !== 2'b00 ||
                rlast !== 1'b1)
                $fatal(1,
                    "Read error: RID=%h RDATA=%h RRESP=%b RLAST=%b; expected=%h",
                    rid, rdata, rresp, rlast, expected_data);

            rready = 1;
            wait_clock;

            @(negedge clk);
            rready = 0;
        end
    endtask

    task read_with_stall;
        input [31:0] address;
        input [3:0] id;
        input [31:0] expected_data;
        reg [31:0] held_data;
        reg [3:0] held_id;
        integer i;
        begin
            // Request one read beat.
            @(negedge clk);
            araddr = address;
            arid = id;
            arlen = 0;
            arsize = 3'd2;
            arburst = 2'b01;
            arvalid = 1;
            rready = 0;

            while (!arready)
                wait_clock;

            wait_clock;

            @(negedge clk);
            arvalid = 0;

            wait (rvalid == 1);
            #1;

            held_data = rdata;
            held_id = rid;

            if (held_data !== expected_data || held_id !== id || rlast !== 1'b1)
                $fatal(1, "Initial stalled read data is incorrect");

            // Keep RREADY low and check that the response remains stable.
            for (i = 0; i < 4; i = i + 1) begin
                wait_clock;
                if (rvalid !== 1'b1 ||
                    rdata !== held_data ||
                    rid !== held_id ||
                    rlast !== 1'b1)
                    $fatal(1, "Read response changed while RREADY was low");
            end

            // Accept the held response.
            @(negedge clk);
            rready = 1;
            wait_clock;

            @(negedge clk);
            rready = 0;

            $display("PASS: read response stayed stable during RREADY stall");
        end
    endtask

    initial begin
        // Reset.
        repeat (3) wait_clock;
        resetn = 1;
        wait_clock;

        // Load counter and read it back.
        axi_write(32'h00000000, 32'h12345678, 4'h1);
        axi_read_check(32'h00000000, 4'h2, 32'h12345678);

        // Enable counter, allow it to increment, then disable it.
        axi_write(32'h00000004, 32'h00000001, 4'h3);
        repeat (3) wait_clock;
        axi_write(32'h00000004, 32'h00000000, 4'h4);

        // Write enable + software reset. Then disable again.
// Disable the counter and pulse software reset.
axi_write(32'h00000004, 32'h00000002, 4'h5);
repeat (2) wait_clock;

// Keep the counter disabled.
axi_write(32'h00000004, 32'h00000000, 4'h6);

        // Software reset should have cleared the counter.
        axi_read_check(32'h00000000, 4'h7, 32'h00000000);

        // Check that read data is held stable while the master stalls.
        read_with_stall(32'h00000000, 4'h8, 32'h00000000);

        $display("PASS: basic, software-reset, and read-stall tests completed");
        $finish;
    end

    initial begin
        #20000;
        $fatal(1, "Simulation timeout");
    end

endmodule