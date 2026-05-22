module interface (
    input wire i_clk,
    input wire i_reset,
    input wire [7:0] alu_data_in,
    output reg [7:0] data_in, 
    input wire tx_done,
    output reg tx_full,
    input wire wr,
    output reg tx_start,

    // señales de recepcion
    input wire rd,
    output reg [7:0] rx_data,
    input wire [7:0] data_in_rx,
    input wire rx_done,
    output reg rx_empty
);
    
    localparam TX_IDLE = 4'b0001;
    localparam SEND_DATA = 4'b0010;
    localparam WAIT_DONE = 4'b0100;


    localparam RX_IDLE = 4'b0001;
    localparam RX_DATA = 4'b0010;
    localparam RX_DONE = 4'b0100;

    reg [3:0] state_tx, next_state_tx, state_rx, next_state_rx;

    //buffer para recepcion
    reg [7:0]  buffer [7:0];
    reg [2:0] bit_index = 0;
    reg rx_empty_aux = 1;
    reg [7:0] rx_data_aux;

    integer i;


always @(posedge i_clk) //Memory
 if (i_reset) begin 
 state_tx <= TX_IDLE;
 end
 else begin
    state_tx <= next_state_tx;
 end


 always @* // Next-state logic
 case (state_tx) 
    TX_IDLE: begin
        if (!tx_full && wr) begin
            next_state_tx = SEND_DATA;
        end else begin
            next_state_tx = TX_IDLE;
        end
    end
    SEND_DATA: begin
        next_state_tx = WAIT_DONE;
    end
    WAIT_DONE: begin
        if (tx_done) begin
            next_state_tx = TX_IDLE;
        end else begin
            next_state_tx = WAIT_DONE;
        end
    end
     default: next_state_tx = TX_IDLE;

 endcase



always @* // Output logic
    case (state_tx)
        TX_IDLE: begin
            tx_start = 0;
            tx_full = 0;
            data_in = 8'b0;
            // No asignar wr aquí, es una entrada
        end
        SEND_DATA: begin
            tx_full = 1;
            tx_start = 1;
            data_in = alu_data_in;
            // No asignar wr aquí, es una entrada
        end
        WAIT_DONE: begin
            tx_start = 0;
            tx_full = 1;
            // Elimina cualquier asignación a wr aquí
        end
        default: begin
            tx_start = 0;
            tx_full = 0;
            data_in = 8'b0;
            // Elimina cualquier asignación a wr aquí
        end
    endcase


always @(posedge i_clk) //Memory
 if (i_reset) begin 
 state_rx <= RX_IDLE;
 end
 else begin
    state_rx <= next_state_rx;
 end


 always @* // Next-state logic
 case (state_rx) 
    RX_IDLE: begin
        if (rx_done || rd == 1) begin
            next_state_rx = RX_DATA;
        end else begin
            next_state_rx = RX_IDLE;
        end
    end
    RX_DATA: begin
        if (rd == 1'b0 && rx_done) begin
            rx_empty_aux = 0;
            buffer[bit_index] = data_in_rx;
            if (bit_index < 8) begin
                bit_index = bit_index + 1;
            end
            next_state_rx = RX_IDLE;
        end else if (rd == 1'b1) begin
            if (bit_index > 0) begin
                rx_data_aux = buffer[0];
                bit_index = bit_index - 1;
                        // Desplazar a la izquierda (FIFO)
            for (i = 0; i < 7; i = i + 1)
                buffer[i] <= buffer[i+1];

            buffer[7] <= 8'b0;
            end 
            
            if (bit_index == -1) begin
                rx_empty_aux = 1;
            end

            next_state_rx = RX_IDLE;
        end else begin
            next_state_rx = RX_DATA; // <--- CORRIGE: antes ponías RX_IDLE, así nunca permanece en RX_DATA si no hay condición
        end
    end
    RX_DONE: begin
        if (rd == 1'b0) begin
            next_state_rx = RX_IDLE;
        end else begin
            next_state_rx = RX_DONE; // <--- Mantente en RX_DONE mientras rd siga en 1
        end
    end
     default: next_state_rx = RX_IDLE;

 endcase



always @* // Output logic
    case (state_rx)
        RX_IDLE: begin
            rx_data = 0;
        end
        RX_DATA: begin
            rx_empty = rx_empty_aux;
        end
        RX_DONE: begin
            rx_data = rx_data_aux;
        end
        default: next_state_rx = RX_IDLE;

 endcase


endmodule
