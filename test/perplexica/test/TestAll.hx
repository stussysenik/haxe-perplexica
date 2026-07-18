package perplexica.test;

import utest.Runner;
import utest.ui.Report;

class TestAll {
    public static function main() {
        var runner = new Runner();
        runner.addCase(new TestHarness());
        runner.addCase(new TestDecode());
        runner.addCase(new TestPatch());
        Report.create(runner);
        runner.run();
    }
}
