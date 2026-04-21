package output

import (
	"fmt"
	"os"
	"strings"
	"text/tabwriter"

	"github.com/platform-engineering/cli/internal/catalog"
	"github.com/platform-engineering/cli/internal/runner"
)

// FormatBlueprintTable prints blueprints as an ASCII table.
func FormatBlueprintTable(blueprints []catalog.Blueprint) {
	w := tabwriter.NewWriter(os.Stdout, 0, 0, 2, ' ', 0)
	fmt.Fprintln(w, "NAME\tCATEGORY\tDESCRIPTION\tVERSION")
	fmt.Fprintln(w, "----\t--------\t-----------\t-------")
	for _, bp := range blueprints {
		fmt.Fprintf(w, "%s\t%s\t%s\t%s\n",
			bp.Metadata.Name,
			bp.Metadata.Category,
			truncate(bp.Metadata.Description, 50),
			bp.Metadata.Version,
		)
	}
	w.Flush()
}

// FormatBlueprintDetail prints a detailed view of a single blueprint.
func FormatBlueprintDetail(bp *catalog.Blueprint) {
	fmt.Printf("Name:        %s\n", bp.Metadata.Name)
	fmt.Printf("Version:     %s\n", bp.Metadata.Version)
	fmt.Printf("Category:    %s\n", bp.Metadata.Category)
	fmt.Printf("Owner:       %s\n", bp.Metadata.Owner)
	fmt.Printf("Description: %s\n", bp.Metadata.Description)
	fmt.Printf("Provider:    %s\n", bp.Spec.Provider)

	if len(bp.Metadata.Tags) > 0 {
		fmt.Printf("Tags:        %s\n", strings.Join(bp.Metadata.Tags, ", "))
	}

	fmt.Printf("Terraform:   source=%s version=%s\n", bp.Spec.Terraform.Source, bp.Spec.Terraform.Version)

	if len(bp.Spec.Inputs) > 0 {
		fmt.Println("\nInputs:")
		w := tabwriter.NewWriter(os.Stdout, 0, 0, 2, ' ', 0)
		fmt.Fprintln(w, "  NAME\tTYPE\tREQUIRED\tDESCRIPTION")
		fmt.Fprintln(w, "  ----\t----\t--------\t-----------")
		for _, in := range bp.Spec.Inputs {
			fmt.Fprintf(w, "  %s\t%s\t%v\t%s\n", in.Name, in.Type, in.Required, in.Description)
		}
		w.Flush()
	}

	if len(bp.Spec.Outputs) > 0 {
		fmt.Println("\nOutputs:")
		w := tabwriter.NewWriter(os.Stdout, 0, 0, 2, ' ', 0)
		fmt.Fprintln(w, "  NAME\tDESCRIPTION")
		fmt.Fprintln(w, "  ----\t-----------")
		for _, out := range bp.Spec.Outputs {
			fmt.Fprintf(w, "  %s\t%s\n", out.Name, out.Description)
		}
		w.Flush()
	}
}

// FormatPolicyReport prints policy violations grouped by scanner name.
func FormatPolicyReport(violations map[string][]runner.PolicyViolation) {
	totalViolations := 0
	for scanner, vs := range violations {
		fmt.Printf("\n=== %s ===\n", strings.ToUpper(scanner))
		if len(vs) == 0 {
			fmt.Println("  No violations found.")
			continue
		}
		w := tabwriter.NewWriter(os.Stdout, 0, 0, 2, ' ', 0)
		fmt.Fprintln(w, "  RULE\tSEVERITY\tFILE\tMESSAGE")
		fmt.Fprintln(w, "  ----\t--------\t----\t-------")
		for _, v := range vs {
			fmt.Fprintf(w, "  %s\t%s\t%s\t%s\n", v.Rule, v.Severity, v.File, v.Message)
		}
		w.Flush()
		totalViolations += len(vs)
	}
	fmt.Printf("\nTotal violations: %d\n", totalViolations)
}

func truncate(s string, max int) string {
	if len(s) <= max {
		return s
	}
	return s[:max-3] + "..."
}
