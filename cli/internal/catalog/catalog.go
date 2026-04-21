package catalog

import (
	"fmt"
	"os"
	"path/filepath"

	"gopkg.in/yaml.v3"
)

type Blueprint struct {
	APIVersion string   `yaml:"apiVersion"`
	Kind       string   `yaml:"kind"`
	Metadata   Metadata `yaml:"metadata"`
	Spec       Spec     `yaml:"spec"`
}

type Metadata struct {
	Name        string   `yaml:"name"`
	Version     string   `yaml:"version"`
	Description string   `yaml:"description"`
	Owner       string   `yaml:"owner"`
	Tags        []string `yaml:"tags"`
	Category    string   `yaml:"category"`
}

type Spec struct {
	Provider  string   `yaml:"provider"`
	Terraform TFSpec   `yaml:"terraform"`
	Inputs    []Input  `yaml:"inputs"`
	Outputs   []Output `yaml:"outputs"`
}

type TFSpec struct {
	Source  string `yaml:"source"`
	Version string `yaml:"version"`
}

type Input struct {
	Name        string      `yaml:"name"`
	Type        string      `yaml:"type"`
	Description string      `yaml:"description"`
	Default     any `yaml:"default,omitempty"`
	Required    bool        `yaml:"required"`
}

type Output struct {
	Name        string `yaml:"name"`
	Description string `yaml:"description"`
}

// LoadAll reads every blueprint.yaml found in subdirectories of catalogPath.
func LoadAll(catalogPath string) ([]Blueprint, error) {
	entries, err := os.ReadDir(catalogPath)
	if err != nil {
		return nil, fmt.Errorf("reading catalog directory %s: %w", catalogPath, err)
	}

	var blueprints []Blueprint
	for _, entry := range entries {
		if !entry.IsDir() {
			continue
		}
		bp, err := loadFromDir(filepath.Join(catalogPath, entry.Name()))
		if err != nil {
			// Skip directories without a valid blueprint.yaml.
			continue
		}
		blueprints = append(blueprints, *bp)
	}
	return blueprints, nil
}

// Load reads a single blueprint by name from the catalog.
func Load(catalogPath, name string) (*Blueprint, error) {
	dir := filepath.Join(catalogPath, name)
	bp, err := loadFromDir(dir)
	if err != nil {
		return nil, fmt.Errorf("loading blueprint %q: %w", name, err)
	}
	return bp, nil
}

func loadFromDir(dir string) (*Blueprint, error) {
	data, err := os.ReadFile(filepath.Join(dir, "blueprint.yaml"))
	if err != nil {
		return nil, fmt.Errorf("reading blueprint.yaml in %s: %w", dir, err)
	}

	var bp Blueprint
	if err := yaml.Unmarshal(data, &bp); err != nil {
		return nil, fmt.Errorf("parsing blueprint.yaml in %s: %w", dir, err)
	}
	return &bp, nil
}
