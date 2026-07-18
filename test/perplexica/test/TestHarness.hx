package perplexica.test;

import utest.Assert;
import utest.Test;

/**
 * Smoke test proving the utest harness runs and reports failures.
 * Superseded by the protocol/reducer suites once `shared/` lands.
 */
class TestHarness extends Test {
    function testRunnerIsWired() {
        Assert.isTrue(true);
    }
}
