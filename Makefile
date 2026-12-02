#=====================================================================
# AXI4-Lite Verification Environment Makefile (Synopsys VCS)
# Location : <project_root>/Makefile
# Layout   : ../src/rtl | ../src/test_bench | ./sim
#=====================================================================

SHELL          := /bin/bash
ENV_SETUP      := source /fetools/synopsys/source/source.sh > /dev/null 2>&1 || true

# ---- Directories ----------------------------------------------------
SIM_DIR        := ./sim
SRC_DIR        := ../src
RTL_DIR        := $(SRC_DIR)/rtl
TB_DIR         := $(SRC_DIR)/test_bench

# ---- Config ---------------------------------------------------------
TEST           ?= wr_rd_simul_rand
SEED           ?=
BASE_SEED      ?= 1000
NUM_RUNS       ?= 1
UVM_VERBOSITY  ?= UVM_MEDIUM
PER_RUN_REPORT ?= 0

# Test suites
SIMUL_TESTS    := wr_rd_simul_rand \
                  wr_rd_simul_v \
                  wr_rd_simul_in \
                  wr_rd_simul_out

RD_AFTER_WR_TESTS := rd_after_wr_with_simul_rand \
                     rd_after_wr_with_awaddr_first_rand \
                     rd_after_wr_with_wdata_first_rand \
                     rd_after_wr_with_simul_v \
                     rd_after_wr_with_awaddr_first_v \
                     rd_after_wr_with_wdata_first_v \
                     rd_after_wr_with_simul_in \
                     rd_after_wr_with_awaddr_first_in \
                     rd_after_wr_with_wdata_first_in \
                     rd_after_wr_with_simul_out \
                     rd_after_wr_with_awaddr_first_out \
                     rd_after_wr_with_wdata_first_out

BACKPRESSURE_TESTS := back_rand \
                      back_v \
                      back_in \
                      back_out

ALL_TESTS      := $(SIMUL_TESTS) $(RD_AFTER_WR_TESTS) $(BACKPRESSURE_TESTS)
TESTLIST       ?= $(ALL_TESTS)

# Include directories (relative to ./sim)
INCDIRS        := +incdir+$(RTL_DIR) \
                  +incdir+$(TB_DIR) \
                  +incdir+$(TB_DIR)/agents \
                  +incdir+$(TB_DIR)/agents/active_agent \
                  +incdir+$(TB_DIR)/environment \
                  +incdir+$(TB_DIR)/globals \
                  +incdir+$(TB_DIR)/interface \
                  +incdir+$(TB_DIR)/sequences \
                  +incdir+$(TB_DIR)/tests

# Top compile list (adjust if tb_inc.sv includes these directly or if you compile explicit files)
FILES := $(TB_DIR)/tb_top.sv

# Compile, License, Coverage, and Assertion Flags
SIMV           := vsim
COV_CFG        := ../config.cfg
LIC_WAIT_OPT   := +vcs+lic+wait
CM_OPTS        := -cm line+cond+fsm+tgl+branch+assert
VCS_CMD        := vcs -full64 -sverilog -ntb_opts uvm-1.2 -timescale=1ns/1ps \
                  -debug_access+all -kdb -lca -assert enable_diag \
                  $(INCDIRS) $(CM_OPTS) -o ./$(SIMV)

DESIGN_VDB     ?= $(SIMV).vdb
SINGLE_ROOT    ?= single_runs
REGR_ROOT      ?= regression_cm
REGR_RUNS_DIR   = $(REGR_ROOT)/runs
REGR_MERGED_DIR = $(REGR_ROOT)/merged
REGR_MERGED     = $(REGR_MERGED_DIR)/simv
REGR_REPORT     = $(REGR_MERGED_DIR)/report

.PHONY: all compile run simul rd_after_wr backpressure regression _regress \
        merge_regression cov clean_regression clean help

all: compile run

compile:
	@mkdir -p $(SIM_DIR)
	$(ENV_SETUP); \
	cd $(SIM_DIR) && $(VCS_CMD) $(FILES) -l compile.log

run:
ifndef TEST
	$(error Usage: make run TEST=<test_name> [SEED=<n>])
endif
	@rm -rf $(SIM_DIR)/$(SINGLE_ROOT)/$(TEST)
	@mkdir -p $(SIM_DIR)/$(SINGLE_ROOT)/$(TEST)
	$(ENV_SETUP); \
	cd $(SIM_DIR) && ./$(SIMV) $(LIC_WAIT_OPT) $(CM_OPTS) -cm_dir $(SINGLE_ROOT)/$(TEST)/simv.vdb \
		-assert report $(SINGLE_ROOT)/$(TEST)/assert.report -assert success \
		+UVM_TESTNAME=$(TEST) +UVM_VERBOSITY=$(UVM_VERBOSITY) \
		$(if $(SEED),+ntb_random_seed=$(SEED),+ntb_random_seed_automatic) \
		-l $(SINGLE_ROOT)/$(TEST)/$(TEST).log
	$(ENV_SETUP); \
	cd $(SIM_DIR) && urg -dir $(DESIGN_VDB) $(SINGLE_ROOT)/$(TEST)/simv.vdb \
		-report $(SINGLE_ROOT)/$(TEST)/report

simul: compile
	@$(MAKE) --no-print-directory _regress TESTLIST="$(SIMUL_TESTS)" REGR_ROOT=regression_cm/simul

rd_after_wr: compile
	@$(MAKE) --no-print-directory _regress TESTLIST="$(RD_AFTER_WR_TESTS)" REGR_ROOT=regression_cm/rd_after_wr

backpressure: compile
	@$(MAKE) --no-print-directory _regress TESTLIST="$(BACKPRESSURE_TESTS)" REGR_ROOT=regression_cm/backpressure

regression: compile
	@$(MAKE) --no-print-directory _regress TESTLIST="$(ALL_TESTS)" REGR_ROOT=regression_cm

_regress:
	@mkdir -p $(SIM_DIR)/$(REGR_RUNS_DIR)
	@rm -f $(SIM_DIR)/$(REGR_ROOT)/vdb_list.txt $(SIM_DIR)/$(REGR_ROOT)/failed_runs.txt
	@$(ENV_SETUP); \
	cd $(SIM_DIR) && \
	t_idx=0; \
	for t in $(TESTLIST); do \
		t_idx=$$((t_idx + 1)); \
		for i in $$(seq 1 $(NUM_RUNS)); do \
			run_dir=$(REGR_RUNS_DIR)/$${t}_run$${i}; \
			vdb=$$run_dir/simv.vdb; \
			log=$$run_dir/$${t}_run$${i}.log; \
			assert_rpt=$$run_dir/assert.report; \
			cur_seed=$$(( $(BASE_SEED) + (t_idx * 1000) + i )); \
			rm -rf $$run_dir; \
			mkdir -p $$run_dir; \
			echo ">>> Running $$t (run $$i/$(NUM_RUNS), seed=$$cur_seed) -> $(SIM_DIR)/$$run_dir"; \
			./$(SIMV) $(LIC_WAIT_OPT) $(CM_OPTS) -cm_dir $$vdb \
				-assert report $$assert_rpt -assert success \
				+UVM_TESTNAME=$$t +UVM_VERBOSITY=$(UVM_VERBOSITY) \
				+ntb_random_seed=$$cur_seed \
				-l $$log; \
			status=$$?; \
			if grep -qE "UVM_FATAL *: *[1-9]|UVM_ERROR *: *[1-9]|\\] FAIL \\||failed at" $$log 2>/dev/null; then \
				status=1; \
			fi; \
			if [ $$status -ne 0 ]; then \
				echo "$$t run $$i (seed=$$cur_seed, exit=$$status) -> $$log" >> $(REGR_ROOT)/failed_runs.txt; \
			fi; \
			if [ -d $$vdb ] && [ -n "$$(ls -A $$vdb 2>/dev/null)" ]; then \
				echo $$vdb >> $(REGR_ROOT)/vdb_list.txt; \
			else \
				echo "$$t run $$i (seed=$$cur_seed, NO VDB) -> $$log" >> $(REGR_ROOT)/failed_runs.txt; \
			fi; \
			if [ "$(PER_RUN_REPORT)" = "1" ] && [ -d $$vdb ]; then \
				urg -dir $(DESIGN_VDB) $$vdb -report $$run_dir/report > /dev/null 2>&1; \
			fi; \
		done; \
	done
	@$(MAKE) --no-print-directory merge_regression REGR_ROOT=$(REGR_ROOT)

merge_regression:
	@if [ ! -s $(SIM_DIR)/$(REGR_ROOT)/vdb_list.txt ]; then \
		echo "!!! No coverage DBs found to merge."; \
		exit 1; \
	fi
	@rm -rf $(SIM_DIR)/$(REGR_MERGED_DIR)
	@mkdir -p $(SIM_DIR)/$(REGR_MERGED_DIR)
	$(ENV_SETUP); \
	cd $(SIM_DIR) && urg -dir $(DESIGN_VDB) $$(cat $(REGR_ROOT)/vdb_list.txt) \
		-dbname $(REGR_MERGED) -report $(REGR_REPORT)
	@if [ -s $(SIM_DIR)/$(REGR_ROOT)/failed_runs.txt ]; then \
		echo ">>> Failing UVM messages:"; \
		grep -H "UVM_ERROR :\|UVM_FATAL :" $(SIM_DIR)/$(REGR_RUNS_DIR)/*/*.log || true; \
	fi

cov:
	@$(ENV_SETUP); \
	cd $(SIM_DIR) && \
	vdbs=$$(ls -d $(SINGLE_ROOT)/*/simv.vdb regression_cm/runs/*/simv.vdb regression_cm/*/runs/*/simv.vdb 2>/dev/null); \
	if [ -z "$$vdbs" ]; then \
		echo "!!! No coverage DBs found."; \
		exit 1; \
	fi; \
	rm -rf cov_merged; mkdir -p cov_merged; \
	urg -dir $(DESIGN_VDB) $$vdbs -dbname cov_merged/simv -report cov_merged/report

clean_regression:
	rm -rf $(SIM_DIR)/regression_cm $(SIM_DIR)/cov_merged

clean:
	@if [ -d $(SIM_DIR) ]; then \
		find $(SIM_DIR) -mindepth 1 -maxdepth 1 -exec rm -rf {} +; \
	fi
	@rm -rf csrc simv.daidir vsim vsim.daidir vsim.vdb ucli.key vc_hdrs.h \
		urgReport DVEfiles verdiLog novas* *.vcd *.fsdb *.vpd

help:
	@echo "Targets: compile | run TEST=<name> [SEED=<n>] | simul | rd_after_wr | backpressure | regression [NUM_RUNS=<n>] | cov | clean_regression | clean"