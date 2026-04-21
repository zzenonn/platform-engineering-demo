package config

import (
	"fmt"
	"sync"

	"github.com/spf13/cobra"
	"github.com/spf13/viper"
)

type Config struct {
	CatalogPath string    `mapstructure:"catalog_path"`
	LogLevel    string    `mapstructure:"log_level"`
	Quiet       bool      `mapstructure:"quiet"`
	AWS         AWSConfig `mapstructure:"aws"`
	Policies    Policies  `mapstructure:"policies"`
}

type AWSConfig struct {
	Region         string `mapstructure:"region"`
	StateBucket    string `mapstructure:"state_bucket"`
	StateLockTable string `mapstructure:"state_lock_table"`
	RoleARN        string `mapstructure:"role_arn"`
}

type Policies struct {
	OPAPath       string `mapstructure:"opa_path"`
	CheckovConfig string `mapstructure:"checkov_config"`
	TFSecRules    string `mapstructure:"tfsec_rules"`
}

var (
	cfg     Config
	cfgOnce sync.Once
)

// Load reads configuration from file, environment, and flags.
func Load(configFile string) error {
	var loadErr error
	cfgOnce.Do(func() {
		// Set defaults before reading any config source.
		viper.SetDefault("catalog_path", "./catalog")
		viper.SetDefault("log_level", "info")
		viper.SetDefault("quiet", false)

		if configFile != "" {
			viper.SetConfigFile(configFile)
		} else {
			viper.SetConfigName("config")
			viper.SetConfigType("yaml")
			viper.AddConfigPath("$HOME/.platform")
			viper.AddConfigPath(".")
		}

		viper.SetEnvPrefix("PLATFORM")
		viper.AutomaticEnv()

		// Read config file; ignore "not found" errors.
		if err := viper.ReadInConfig(); err != nil {
			if _, ok := err.(viper.ConfigFileNotFoundError); !ok {
				// Only fail on errors that are not "file not found".
				loadErr = fmt.Errorf("reading config: %w", err)
				return
			}
		}

		if err := viper.Unmarshal(&cfg); err != nil {
			loadErr = fmt.Errorf("unmarshaling config: %w", err)
		}
	})
	return loadErr
}

// BindFlags binds persistent flags to viper keys.
func BindFlags(cmd *cobra.Command) {
	_ = viper.BindPFlag("catalog_path", cmd.PersistentFlags().Lookup("catalog-path"))
	_ = viper.BindPFlag("log_level", cmd.PersistentFlags().Lookup("log-level"))
	_ = viper.BindPFlag("quiet", cmd.PersistentFlags().Lookup("quiet"))
}

// Get returns the loaded configuration, re-reading viper values
// so that flag bindings are picked up after Load() runs.
func Get() Config {
	_ = viper.Unmarshal(&cfg)
	return cfg
}
