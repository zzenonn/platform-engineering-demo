package main

import (
	"fmt"
	"os"

	"github.com/spf13/cobra"

	"github.com/platform-engineering/cli/internal/catalog"
	"github.com/platform-engineering/cli/internal/config"
	"github.com/platform-engineering/cli/internal/output"
)

var catalogCmd = &cobra.Command{
	Use:   "catalog",
	Short: "Browse the service catalog",
}

var catalogListCmd = &cobra.Command{
	Use:   "list",
	Short: "List all available blueprints",
	RunE: func(cmd *cobra.Command, args []string) error {
		cfg := config.Get()
		blueprints, err := catalog.LoadAll(cfg.CatalogPath)
		if err != nil {
			return fmt.Errorf("loading catalog: %w", err)
		}
		if len(blueprints) == 0 {
			fmt.Println("No blueprints found.")
			return nil
		}
		output.FormatBlueprintTable(blueprints)
		return nil
	},
}

var catalogDescribeCmd = &cobra.Command{
	Use:   "describe <name>",
	Short: "Show details of a specific blueprint",
	Args:  cobra.ExactArgs(1),
	RunE: func(cmd *cobra.Command, args []string) error {
		cfg := config.Get()
		bp, err := catalog.Load(cfg.CatalogPath, args[0])
		if err != nil {
			fmt.Fprintf(os.Stderr, "Error: %v\n", err)
			os.Exit(1)
		}
		output.FormatBlueprintDetail(bp)
		return nil
	},
}

func init() {
	catalogCmd.AddCommand(catalogListCmd)
	catalogCmd.AddCommand(catalogDescribeCmd)
}
