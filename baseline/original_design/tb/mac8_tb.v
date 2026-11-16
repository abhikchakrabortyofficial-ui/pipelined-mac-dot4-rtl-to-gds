
`timescale 1ns/1ps

// Self-checking testbench for the 8-bit MAC unit
module mac8_tb;

    reg         clk;
    reg         reset;
    reg         enable;
    reg  [7:0]  A;
    reg  [7:0]  B;
    wire [19:0] Y;

    // Reference model variables
    reg  [19:0] expected;
    reg  [15:0] random_product;
    reg  [7:0]  random_A;
    reg  [7:0]  random_B;
    reg         random_enable;
    reg         random_reset;

    integer test_count;
    integer random_count;
    integer i;

    // Instantiate the MAC (Device Under Test)
    mac8 dut (
        .clk    (clk),
        .reset  (reset),
        .enable (enable),
        .A      (A),
        .B      (B),
        .Y      (Y)
    );

    // Generate clock: 10 ns period
    always #5 clk = ~clk;


    // Task to apply inputs and check output
    task apply_and_check;

        input       rst_i;
        input       en_i;
        input [7:0] a_i;
        input [7:0] b_i;

        reg [15:0] model_product;

        begin

            // Apply inputs at negative clock edge
            @(negedge clk);

            reset  = rst_i;
            enable = en_i;
            A      = a_i;
            B      = b_i;

            // Wait for next positive clock edge
            @(posedge clk);


            // Update independent reference model
            if (rst_i) begin

                expected = 20'd0;

            end

            else if (en_i) begin

                model_product = a_i * b_i;

                expected = expected +
                           {4'b0000, model_product};

            end

            // Otherwise expected remains unchanged
            // Allow non-blocking assignments to update
            #1;

            test_count = test_count + 1;

            // Compare actual and expected outputs
            if (Y !== expected) begin

                $display("FAIL at time %0t", $time);

                $display("Test = %0d", test_count);

                $display("Reset = %b Enable = %b",
                         rst_i, en_i);

                $display("A = %0d B = %0d",
                         a_i, b_i);

                $display("Expected Y = %0d",
                         expected);

                $display("Actual Y = %0d", Y);

                $fatal(1, "MAC verification failed.");

            end

        end

    endtask


    // Main test sequence
    initial begin

        // Generate waveform file
        $dumpfile("mac8.vcd");
        $dumpvars(0, mac8_tb);

        // Initialize signals
        clk          = 1'b0;
        reset        = 1'b0;
        enable       = 1'b0;
        A            = 8'd0;
        B            = 8'd0;

        expected     = 20'd0;

        test_count   = 0;
        random_count = 0;


        $display("========================================");
        $display(" Starting 8-bit MAC Verification");
        $display("========================================");


        // ------------------------------------
        // TEST 1: RESET, ACCUMULATION AND HOLD
        // ------------------------------------

        $display("\nRunning directed functional tests...");

        // Test 1: Synchronous reset
        apply_and_check(1'b1, 1'b0, 8'd0, 8'd0);

        // Test 2: First accumulation (10 x 5)
        apply_and_check(1'b0, 1'b1, 8'd10, 8'd5);

        // Test 3: Second accumulation (20 x 3)
        apply_and_check(1'b0, 1'b1, 8'd20, 8'd3);

        // Test 4: Third accumulation (4 x 5)
        apply_and_check(1'b0, 1'b1, 8'd4, 8'd5);

        // Test 5: Hold operation
        apply_and_check(1'b0, 1'b0, 8'd100, 8'd100);

        // Test 6: Reset again
        apply_and_check(1'b1, 1'b0, 8'd100, 8'd100);

        // Test 7: Reset priority over enable
        apply_and_check(1'b1, 1'b1, 8'd255, 8'd255);


        $display("Directed functional tests passed.");


        // ------------------------------------
        // TEST 2: BOUNDARY CASES
        // ------------------------------------

        $display("\nRunning boundary tests...");

        // A = 0, B = 0
        apply_and_check(1'b0, 1'b1, 8'd0, 8'd0);

        // A = 0
        apply_and_check(1'b0, 1'b1, 8'd0, 8'd255);

        // B = 0
        apply_and_check(1'b0, 1'b1, 8'd255, 8'd0);

        // A = 255
        apply_and_check(1'b0, 1'b1, 8'd255, 8'd1);

        // B = 255
        apply_and_check(1'b0, 1'b1, 8'd1, 8'd255);

        // Maximum multiplication: 255 x 255
        apply_and_check(1'b0, 1'b1, 8'd255, 8'd255);


        $display("Boundary tests passed.");


        // ------------------------------------
        // TEST 3: 1000 RANDOM TEST CASES
        // ------------------------------------

        $display("\nRunning 1000 random test cases...");

        for (i = 0; i < 1000; i = i + 1) begin

            // Generate random 8-bit inputs
            random_A = $urandom_range(0, 255);

            random_B = $urandom_range(0, 255);

            // Random enable
            random_enable = $urandom_range(0, 1);

            // Random reset (approximately 1 in 32 cases)
            random_reset = ($urandom_range(0, 31) == 0);

            // Apply and verify
            apply_and_check(
                random_reset,
                random_enable,
                random_A,
                random_B
            );

            random_count = random_count + 1;

        end


        // ------------------------------------
        // FINAL VERIFICATION SUMMARY
        // ------------------------------------

        $display("\n========================================");

        $display(" PASS: ALL MAC VERIFICATION TESTS PASSED");

        $display(" Total test cases = %0d", test_count);

        $display(" Random test cases = %0d", random_count);

        $display("========================================");

        $finish;

    end

endmodule
