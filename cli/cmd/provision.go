package main

import (
	"bufio"
	"context"
	"fmt"
	"os"
	"strings"

	"github.com/spf13/cobra"

	"github.com/platform-engineering/cli/internal/catalog"
	"github.com/platform-engineering/cli/internal/config"
	"github.com/platform-engineering/cli/internal/runner"
)

var provisionCmd = &cobra.Command{
	Use:   "provision <blueprint-name>",
	Short: "Provision infrastructure from a blueprint",
	Args:  cobra.ExactArgs(1),
	RunE:  runProvision,
}

func init() {
	provisionCmd.Flags().String("env", "", "Target environment (dev, staging, prod)")
	provisionCmd.Flags().String("region", "", "AWS region")
	provisionCmd.Flags().String("owner", "", "Resource owner")
	provisionCmd.Flags().String("cost-center", "", "Cost center tag")
	provisionCmd.Flags().StringSlice("var", nil, "Additional variables (key=value)")
	provisionCmd.Flags().Bool("plan-only", false, "Only run terraform plan")
	provisionCmd.Flags().Bool("auto-approve", false, "Skip confirmation prompt")

	_ = provisionCmd.MarkFlagRequired("env")
	_ = provisionCmd.MarkFlagRequired("region")
	_ = provisionCmd.MarkFlagRequired("owner")
	_ = provisionCmd.MarkFlagRequired("cost-center")
}

func runProvision(cmd *cobra.Command, args []string) error {
	blueprintName := args[0]
	cfg := config.Get()
	ctx := context.Background()

	// Validate environment value.
	env, _ := cmd.Flags().GetString("env")
	if env != "dev" && env != "staging" && env != "prod" {
		return fmt.Errorf("--env must be one of: dev, staging, prod")
	}

	// Verify blueprint exists.
	bp, err := catalog.Load(cfg.CatalogPath, blueprintName)
	if err != nil {
		return fmt.Errorf("loading blueprint: %w", err)
	}
	fmt.Printf("Provisioning blueprint: %s (v%s)\n", bp.Metadata.Name, bp.Metadata.Version)

	// Build terraform variables.
	region, _ := cmd.Flags().GetString("region")
	owner, _ := cmd.Flags().GetString("owner")
	costCenter, _ := cmd.Flags().GetString("cost-center")
	extra, _ := cmd.Flags().GetStringSlice("var")
	vars := runner.BuildVars(env, region, owner, costCenter, extra)

	// Determine working directory (blueprint terraform source).
	workDir := bp.Spec.Terraform.Source

	// Build backend config from platform config.
	backend := map[string]string{}
	if cfg.AWS.StateBucket != "" {
		backend["bucket"] = cfg.AWS.StateBucket
	}
	if cfg.AWS.StateLockTable != "" {
		backend["dynamodb_table"] = cfg.AWS.StateLockTable
	}
	if cfg.AWS.Region != "" {
		backend["region"] = cfg.AWS.Region
	}

	// Init.
	fmt.Println("Running terraform init...")
	if err := runner.TerraformInit(ctx, workDir, backend); err != nil {
		return err
	}

	// Plan.
	fmt.Println("Running terraform plan...")
	planOutput, err := runner.TerraformPlan(ctx, workDir, vars)
	if err != nil {
		return err
	}
	fmt.Println(planOutput)

	// OPA policy gate: evaluate plan against policies before allowing apply.
	if cfg.Policies.OPAPath != "" {
		fmt.Println("Evaluating OPA policies against plan...")
		planJSONPath, err := runner.TerraformShowJSON(ctx, workDir, "tfplan")
		if err != nil {
			return fmt.Errorf("generating plan JSON: %w", err)
		}
		violations, err := runner.OPAEvalPlanJSON(ctx, planJSONPath, cfg.Policies.OPAPath)
		if err != nil {
			return fmt.Errorf("OPA evaluation: %w", err)
		}
		if len(violations) > 0 {
			fmt.Fprintf(os.Stderr, "\nOPA policy check FAILED (%d violation(s)):\n", len(violations))
			for _, v := range violations {
				fmt.Fprintf(os.Stderr, "  [%s] %s\n", v.Rule, v.Message)
			}
			return fmt.Errorf("provisioning blocked by OPA policies")
		}
		fmt.Println("OPA policy check passed.")
	}

	planOnly, _ := cmd.Flags().GetBool("plan-only")
	if planOnly {
		fmt.Println("Plan-only mode: stopping before apply.")
		return nil
	}

	// Confirm unless auto-approve.
	autoApprove, _ := cmd.Flags().GetBool("auto-approve")
	if !autoApprove {
		fmt.Print("Apply? (yes/no): ")
		scanner := bufio.NewScanner(os.Stdin)
		scanner.Scan()
		answer := strings.TrimSpace(scanner.Text())
		if answer != "yes" {
			fmt.Println("Aborted.")
			return nil
		}
	}

	// Apply.
	fmt.Println("Running terraform apply...")
	if err := runner.TerraformApply(ctx, workDir); err != nil {
		return err
	}
	fmt.Println("Apply complete.")
	return nil
}
