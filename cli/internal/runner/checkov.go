package runner

import (
	"bytes"
	"context"
	"encoding/json"
	"fmt"
	"os/exec"
)

type checkovOutput struct {
	Results struct {
		FailedChecks []struct {
			CheckID     string `json:"check_id"`
			CheckResult struct {
				Result string `json:"result"`
			} `json:"check_result"`
			Description string `json:"description"`
			FilePath    string `json:"file_path"`
			Severity    string `json:"severity"`
		} `json:"failed_checks"`
	} `json:"results"`
}

// CheckovScan runs checkov against the target path with an optional config file.
func CheckovScan(ctx context.Context, targetPath, configPath string) ([]PolicyViolation, error) {
	args := []string{"-d", targetPath, "-o", "json"}
	if configPath != "" {
		args = append(args, "--config-file", configPath)
	}

	cmd := exec.CommandContext(ctx, "checkov", args...)

	var stdout, stderr bytes.Buffer
	cmd.Stdout = &stdout
	cmd.Stderr = &stderr

	// checkov exits non-zero when it finds violations, so we check output first.
	_ = cmd.Run()

	if stdout.Len() == 0 {
		return nil, fmt.Errorf("checkov produced no output: %s", stderr.String())
	}

	var result checkovOutput
	if err := json.Unmarshal(stdout.Bytes(), &result); err != nil {
		return nil, fmt.Errorf("parsing checkov output: %w", err)
	}

	var violations []PolicyViolation
	for _, check := range result.Results.FailedChecks {
		sev := check.Severity
		if sev == "" {
			sev = "MEDIUM"
		}
		violations = append(violations, PolicyViolation{
			Rule:     check.CheckID,
			Severity: sev,
			Message:  check.Description,
			File:     check.FilePath,
		})
	}
	return violations, nil
}
