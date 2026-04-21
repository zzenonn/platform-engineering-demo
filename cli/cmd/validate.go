package main

import (
	"context"
	"fmt"
	"os"

	"github.com/spf13/cobra"

	"github.com/platform-engineering/cli/internal/config"
	"github.com/platform-engineering/cli/internal/output"
	"github.com/platform-engineering/cli/internal/runner"
)

var validateCmd = &cobra.Command{
	Use:   "validate <path>",
	Short: "Run policy validation against Terraform code",
	Args:  cobra.ExactArgs(1),
	RunE:  runValidate,
}

func init() {
	validateCmd.Flags().Bool("opa", false, "Run OPA evaluation only")
	validateCmd.Flags().Bool("checkov", false, "Run Checkov scan only")
	validateCmd.Flags().Bool("tfsec", false, "Run tfsec scan only")
	validateCmd.Flags().Bool("schema", false, "Run schema validation only")
}

func runValidate(cmd *cobra.Command, args []string) error {
	targetPath := args[0]
	cfg := config.Get()
	ctx := context.Background()

	useOPA, _ := cmd.Flags().GetBool("opa")
	useCheckov, _ := cmd.Flags().GetBool("checkov")
	useTFSec, _ := cmd.Flags().GetBool("tfsec")
	useSchema, _ := cmd.Flags().GetBool("schema")

	// If no specific scanner is selected, run all.
	runAll := !useOPA && !useCheckov && !useTFSec && !useSchema

	results := map[string][]runner.PolicyViolation{}
	hasError := false

	if runAll || useOPA {
		violations, err := runner.OPAEval(ctx, targetPath, cfg.Policies.OPAPath)
		if err != nil {
			fmt.Fprintf(os.Stderr, "Warning: OPA evaluation failed: %v\n", err)
			hasError = true
		} else {
			results["opa"] = violations
		}
	}

	if runAll || useCheckov {
		violations, err := runner.CheckovScan(ctx, targetPath, cfg.Policies.CheckovConfig)
		if err != nil {
			fmt.Fprintf(os.Stderr, "Warning: Checkov scan failed: %v\n", err)
			hasError = true
		} else {
			results["checkov"] = violations
		}
	}

	if runAll || useTFSec {
		violations, err := runner.TFSecScan(ctx, targetPath, cfg.Policies.TFSecRules)
		if err != nil {
			fmt.Fprintf(os.Stderr, "Warning: tfsec scan failed: %v\n", err)
			hasError = true
		} else {
			results["tfsec"] = violations
		}
	}

	if runAll || useSchema {
		// Schema validation is a placeholder for now.
		fmt.Println("Schema validation: not yet implemented.")
	}

	output.FormatPolicyReport(results)

	// Exit non-zero if any violations were found.
	totalViolations := 0
	for _, vs := range results {
		totalViolations += len(vs)
	}
	if totalViolations > 0 || hasError {
		os.Exit(1)
	}
	return nil
}
