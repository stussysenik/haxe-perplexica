package perplexica.test;

import utest.Runner;
import utest.ui.Report;

class TestAll {
    public static function main() {
        var runner = new Runner();
        runner.addCase(new TestHarness());
        runner.addCase(new TestDecode());
        runner.addCase(new TestPatch());
        runner.addCase(new TestSse());
        runner.addCase(new TestGql());
        runner.addCase(new TestStore());
        runner.addCase(new TestMarkdown());
        runner.addCase(new TestTokens());
        runner.addCase(new TestComponentStyles());
        Report.create(runner);
        runner.run();
    }
}
