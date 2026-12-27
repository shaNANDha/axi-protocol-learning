module counter_core(
    input clk,
    input resetn,
    input enable,
    input sw_reset,

    input load,
    input [31:0] load_data,

    output reg [31:0] count
);

always @(posedge clk) begin
    if (!resetn)
        count <= 32'b0;

    else if (sw_reset)
        count <= 32'b0;

    else if (load)
        count <= load_data;

    else if (enable)
        count <= count + 32'd1;
end

endmodule