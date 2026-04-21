package runner

import (
	"bytes"
	"context"
	"fmt"
	"os/exec"
	"strings"
)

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
