import Darwin

signal(SIGPIPE, SIG_IGN)
let words = Array(CommandLine.arguments.dropFirst())
if let first = words.first, first != "-rest" { exit(Commands.run(words)) }
App.start(isBack: words.first == "-rest")
