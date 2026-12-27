module counter_core_lite(
    input clk,resetn,
    input enable,
    input sw_reset,

    output reg [31:0] count
);
always @(posedge clk) begin
    if(!resetn) 
    count <= 32'b0;
    else if(sw_reset)
    count <= 32'b0;
    else if(enable)
    count <= count + 32'd1;
end
endmodule

