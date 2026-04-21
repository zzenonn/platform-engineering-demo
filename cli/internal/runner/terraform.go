package runner

import (
	"bytes"
	"context"
	"fmt"
	"os"
	"os/exec"
	"path/filepath"
	"strings"
)

func writeFile(dir, name string, data []byte) error {
	return os.WriteFile(filepath.Join(dir, name), data, 0644)
}

// TerraformInit runs terraform init with the given backend configuration.
func TerraformInit(ctx context.Context, workDir string, backend map[string]string) error {
	args := []string{"init"}
	for k, v := range backend {
		args = append(args, fmt.Sprintf("-backend-config=%s=%s", k, v))
	}

	cmd := exec.CommandContext(ctx, "terraform", args...)
	cmd.Dir = workDir

	var stderr bytes.Buffer
	cmd.Stderr = &stderr

	if err := cmd.Run(); err != nil {
		return fmt.Errorf("terraform init: %w\n%s", err, stderr.String())
	}
	return nil
}

// TerraformPlan runs terraform plan and returns the plan output.
func TerraformPlan(ctx context.Context, workDir string, vars map[string]string) (string, error) {
	args := []string{"plan", "-out=tfplan", "-json"}
	for k, v := range vars {
		args = append(args, fmt.Sprintf("-var=%s=%s", k, v))
	}

	cmd := exec.CommandContext(ctx, "terraform", args...)
	cmd.Dir = workDir

	var stdout, stderr bytes.Buffer
	cmd.Stdout = &stdout
	cmd.Stderr = &stderr

	if err := cmd.Run(); err != nil {
		return "", fmt.Errorf("terraform plan: %w\n%s", err, stderr.String())
	}
	return stdout.String(), nil
}

// TerraformShowJSON converts a plan file to JSON for policy evaluation.
func TerraformShowJSON(ctx context.Context, workDir, planFile string) (string, error) {
	jsonPath := planFile + ".json"
	cmd := exec.CommandContext(ctx, "terraform", "show", "-json", planFile)
	cmd.Dir = workDir

	var stdout, stderr bytes.Buffer
	cmd.Stdout = &stdout
	cmd.Stderr = &stderr

	if err := cmd.Run(); err != nil {
		return "", fmt.Errorf("terraform show -json: %w\n%s", err, stderr.String())
	}

	// Write JSON to file for OPA to read
	if err := writeFile(workDir, jsonPath, stdout.Bytes()); err != nil {
		return "", fmt.Errorf("writing plan JSON: %w", err)
	}
	return filepath.Join(workDir, jsonPath), nil
}

// TerraformApply runs terraform apply on an existing plan file.
func TerraformApply(ctx context.Context, workDir string) error {
	cmd := exec.CommandContext(ctx, "terraform", "apply", "-json", "tfplan")
	cmd.Dir = workDir

	var stderr bytes.Buffer
	cmd.Stderr = &stderr

	if err := cmd.Run(); err != nil {
		return fmt.Errorf("terraform apply: %w\n%s", err, stderr.String())
	}
	return nil
}

// BuildVars merges flag-level key=value pairs into a vars map.
func BuildVars(env, region, owner, costCenter string, extra []string) map[string]string {
	vars := map[string]string{
		"environment": env,
		"region":      region,
		"owner":       owner,
		"cost_center": costCenter,
	}
	for _, kv := range extra {
		parts := strings.SplitN(kv, "=", 2)
		if len(parts) == 2 {
			vars[parts[0]] = parts[1]
		}
	}
	return vars
}
