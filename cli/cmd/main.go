package main

import (
	"fmt"
	"os"

	"github.com/spf13/cobra"

	"github.com/platform-engineering/cli/internal/config"
)

var (
	version    = "0.1.0"
	cfgFile    string
)

var rootCmd = &cobra.Command{
	Use:   "platform",
	Short: "Platform Engineering IDP CLI - Self-service infrastructure provisioning",
	Long: `A CLI tool for the Internal Developer Platform (IDP).
Browse the service catalog, provision infrastructure from blueprints,
and validate Terraform code against organizational policies.`,
	SilenceUsage: true,
}

var versionCmd = &cobra.Command{
	Use:   "version",
	Short: "Print the CLI version",
	Run: func(cmd *cobra.Command, args []string) {
		fmt.Printf("platform version %s\n", version)
	},
}

func init() {
	cobra.OnInitialize(initConfig)

	rootCmd.PersistentFlags().StringVar(&cfgFile, "config", "", "config file (default $HOME/.platform/config.yaml)")
	rootCmd.PersistentFlags().String("log-level", "info", "log level (debug, info, warn, error)")
	rootCmd.PersistentFlags().String("catalog-path", "./catalog", "path to the blueprint catalog")
	rootCmd.PersistentFlags().Bool("quiet", false, "suppress non-essential output")

	config.BindFlags(rootCmd)

	rootCmd.AddCommand(catalogCmd)
	rootCmd.AddCommand(provisionCmd)
	rootCmd.AddCommand(validateCmd)
	rootCmd.AddCommand(versionCmd)
}

func initConfig() {
	if err := config.Load(cfgFile); err != nil {
		fmt.Fprintf(os.Stderr, "Error loading config: %v\n", err)
		os.Exit(1)
	}
}

func main() {
	if err := rootCmd.Execute(); err != nil {
		os.Exit(1)
	}
}
