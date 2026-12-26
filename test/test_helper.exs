# ExUnit runs the tests in random order with a printed seed (`mix test --seed <n>` repeats a run, property tests
# included).
Logger.configure(level: :warning)
Code.require_file("support/host_app.exs", __DIR__)
ExUnit.start()
