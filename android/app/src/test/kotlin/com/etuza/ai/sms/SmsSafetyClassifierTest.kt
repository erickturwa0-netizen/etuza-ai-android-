package com.etuza.ai.sms

import org.junit.Assert.assertEquals
import org.junit.Test

class SmsSafetyClassifierTest {
    @Test fun ordinaryMessageIsAllowed() {
        assertEquals(SmsSafetyClassifier.Decision.ALLOW_AUTO_REPLY, SmsSafetyClassifier.classify("+255712345678", "Habari, ukoje?").decision)
    }
    @Test fun verificationMessageIsBlocked() {
        assertEquals(SmsSafetyClassifier.Decision.BLOCK, SmsSafetyClassifier.classify("+255712345678", "Your verification code is 482913").decision)
    }
}
