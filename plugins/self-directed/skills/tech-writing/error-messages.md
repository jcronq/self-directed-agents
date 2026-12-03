# Error messages and failure findings

Paraphrased from Google's error message course, https://developers.google.com/tech-writing/error-messages. Part of the `tech-writing` skill; the numbers continue its list. The rules:

39. **Say what went wrong and how to fix it.** "Upload failed: file exceeds 10 MB. Compress or split the file." Those two questions every message must answer.
40. State exactly what failed. "Bad directory." becomes a message that names the directory and says it exists but is not writable.
41. Name the offending value and the constraint it broke. "Bid is too low" becomes "The specified bid ($5) is below the minimum bid ($8)."
42. State limits and requirements instead of assuming the reader knows them. "Time-out exceeded" becomes "Time-out (30s) exceeded."
43. Give the fix as steps and add a valid example. "Invalid email" becomes "Missing @ and domain. Example: robin@example.com." For a fix longer than about two steps, link to docs.
44. Keep it short but not cryptic. "Unable to establish connection to the SQL database" becomes "Can't connect to the SQL database." Do not shrink it to "Unsupported."
45. Avoid double negatives, hidden negatives ("prevents ... forbidding") and exceptions to exceptions. "You cannot not invoke this flag" becomes "You must invoke this flag."
46. Write for the people who read the message. Use their vocabulary, and beware the curse of knowledge.
47. Use one term per thing and one message per problem. No synonyms for variety.
48. Set the tone: be positive ("Enter a name.") and state the fix plainly. Do not blame the reader, and avoid humor. Do not over-apologize: drop "sorry" and "please".
49. Put the message next to the error (a caret under the bad token). Use progressive disclosure for long messages. Never rely on color alone.
50. Never fail silently, and never hide the root cause behind "Server error". Raise errors early and include the error code. Add a stable error identifier that survives rewording, so logs can be searched.

In a failure finding (a review, a test report, a bug report), apply 39-43 to the finding itself: the failure, the exact value or command, the expected result, and the fix or next step.
