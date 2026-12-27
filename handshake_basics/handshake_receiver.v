module handshake_receiver(
    input clk , rst,
    input valid,
    input [7:0] data_in,

    output ready,
    output reg [7:0] received_count

);

assign ready = 1'b1;

always @(posedge clk ) begin
    if(rst)
    received_count <= 8'b0;
    else if(valid && ready)
    received_count <= received_count + 1'b1;
end

endmodule