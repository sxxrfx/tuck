import Darwin

signal(SIGPIPE, SIG_IGN) // Someone who asks and doesn't wait for the answer must not end the app.
let words = Array(CommandLine.arguments.dropFirst())
if let first = words.first, first != "-rest" { exit(Commands.run(words)) }
App.start(isBack: words.first == "-rest")
