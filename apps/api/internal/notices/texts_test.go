package notices

import "testing"

func TestATemperatureIsWrittenAsInTheApp(t *testing.T) {
	t.Parallel()
	for in, want := range map[float64]string{4: "+4°", 0.4: "0°", -0.4: "0°", 0: "0°", -0.6: "-1°", -12: "-12°", 0.5: "+1°"} {
		if got := degrees(in); got != want {
			t.Errorf("%v is %q, want %q", in, got, want)
		}
	}
}
