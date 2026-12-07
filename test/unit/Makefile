# Plain Icarus Verilog unit tests for every building block (run with: make -C test/unit)
SRC = ../../src/tt_um_pe8sutd_xor_nn.v
TBS = tb_units tb_xor_neural_network tb_tt_um_pe8sutd_xor_nn

all: $(TBS)

$(TBS):
	iverilog -g2012 -o $@.vvp $(SRC) $@.v
	vvp -n $@.vvp | tee $@.log
	@grep -q "TEST.* PASSED\|TESTS PASSED" $@.log || (echo "$@ FAILED" && exit 1)

clean:
	rm -f *.vvp *.vcd *.log xor_nn_output.txt

.PHONY: all clean $(TBS)
