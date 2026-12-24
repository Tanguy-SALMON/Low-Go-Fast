module main

fn test_parse_options_defaults_step_to_one() {
	options := parse_options(['data', 'out.txt', '4'])!
	assert options == Options{
		data_dir: 'data'
		out_file: 'out.txt'
		threads:  4
		step:     1
	}
}

fn test_parse_options_reads_step() {
	assert parse_options(['data', 'out.txt', '1', '16'])!.step == 16
}

fn test_parse_options_rejects_bad_input() {
	bad := [
		[]string{},
		['data', 'out.txt'],
		['data', 'out.txt', '1', '2', '3'],
		['data', 'out.txt', '0'],
		['data', 'out.txt', '-1'],
		['data', 'out.txt', 'two'],
		['data', 'out.txt', '1.5'],
		['data', 'out.txt', ''],
		['data', 'out.txt', '1', '0'],
		['data', 'out.txt', '1', 'x'],
	]
	for args in bad {
		if _ := parse_options(args) {
			assert false, 'accepted ${args}'
		}
	}
}
