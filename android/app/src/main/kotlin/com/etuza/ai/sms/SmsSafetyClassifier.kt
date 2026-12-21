package com.etuza.ai.sms

/**
 * Conservative local gate for automatic SMS replies.
 *
 * Only clearly person-to-person messages from ordinary numeric phone numbers
 * may proceed. Any uncertainty must result in BLOCK.
 */
object SmsSafetyClassifier {
    enum class Decision { ALLOW_AUTO_REPLY, BLOCK }

    data class Result(val decision: Decision, val reason: String)

    private val otpPatterns = listOf(
        Regex("""\b(?:otp|one[ -]?time password|verification code|security code|login code|passcode)\b""", RegexOption.IGNORE_CASE),
        Regex("""\b(?:code|pin)\s*(?:is|:|=)?\s*\d{4,8}\b""", RegexOption.IGNORE_CASE),
        Regex("""\b\d{4,8}\s+(?:is your|as your)\s+(?:otp|code|pin)\b""", RegexOption.IGNORE_CASE)
    )
    private val financeTerms = Regex(
        """\b(?:bank|banking|account|card|visa|mastercard|transaction|transferred|transfer|withdrawal|deposit|balance|payment|paid|paybill|till number|mpesa|m-pesa|tigopesa|airtel money|halopesa|wallet|loan|credit|debit|fraud|suspicious activity|password reset|password changed|sign[ -]?in alert)\b""",
        RegexOption.IGNORE_CASE
    )
    private val marketingTerms = Regex(
        """\b(?:promo(?:tion)?|discount|offer|limited time|subscribe|unsubscribe|advert|campaign|win(?:ner)?|prize|free entry|buy now|deal of the day|opt out)\b""",
        RegexOption.IGNORE_CASE
    )
    private val optOutTerms = Regex("""\b(?:stop|unsubscribe|cancel|quit|end)\b""", RegexOption.IGNORE_CASE)

    fun classify(sender: String?, body: String?): Result {
        val from = sender?.trim().orEmpty()
        val message = body?.trim().orEmpty()
        if (from.isEmpty() || message.isEmpty()) return block("Missing sender or message")
        if (!from.matches(Regex("""\+?[0-9][0-9 .()\-]{5,19}"""))) {
            return block("Sender is not a normal phone number")
        }
        val digits = from.filter(Char::isDigit)
        if (digits.length < 7) return block("Short-code or service sender")
        if (otpPatterns.any { it.containsMatchIn(message) }) return block("Possible OTP or verification message")
        if (financeTerms.containsMatchIn(message)) return block("Possible bank, payment, or security message")
        if (marketingTerms.containsMatchIn(message)) return block("Possible promotional message")
        if (optOutTerms.containsMatchIn(message)) return block("Opt-out or stop instruction")
        if (message.length > 1200) return block("Message is unusually long")
        return Result(Decision.ALLOW_AUTO_REPLY, "Ordinary person-to-person message")
    }

    private fun block(reason: String) = Result(Decision.BLOCK, reason)
}
