% Copyright (c) 2026 CAE Tech Limited
% SPDX-License-Identifier: MIT

function tests = test_transform()
tests = {@no_transform, @parses_inv, @parses_aff, @spaces, @numbers, @invalid, @apply_floats, ...
    @apply_booleans, @apply_integers, @apply_integer_edges, @apply_cells, @format_round_trips};
end

function no_transform()
expect_same(recon.transform.parse([]), []);
expect_same(recon.transform.parse(''), []);
expect_same(recon.transform.parse('   '), []);
expect_same(recon.transform.apply([], [1 2]), [1 2]);
end

function parses_inv()
expect_same(recon.transform.parse('inv'), struct('kind', 'inv'));
expect_same(recon.transform.parse(" inv "), struct('kind', 'inv'));
end

function parses_aff()
t = recon.transform.parse('aff(2,3)');
expect_same(t, struct('kind', 'aff', 'scale', 2, 'offset', 3));
t = recon.transform.parse('aff(-1.5e-3,+.5)');
expect_same(t.scale, -1.5e-3);
expect_same(t.offset, 0.5);
end

function spaces()
% Only U+0020 is ignored, anywhere (8.1.1)
t = recon.transform.parse(' a f f ( 1 . 5 , - 2 e 1 ) ');
expect_same([t.scale t.offset], [1.5 -20]);
expect_error(@() recon.transform.parse(sprintf('aff(1,\t2)')), 'recon:transform:invalid');
expect_error(@() recon.transform.parse(sprintf('inv\n')), 'recon:transform:invalid');
end

function numbers()
cases = {'1', 1; '1.', 1; '.5', 0.5; '-0.25', -0.25; '+3', 3; '1e3', 1000; '1E-2', 0.01; ...
    '2.5e+2', 250; '0', 0; '123456789012345678', 123456789012345678};
for k = 1:size(cases, 1)
    t = recon.transform.parse(['aff(' cases{k, 1} ',0)']);
    expect_same(t.scale, cases{k, 2}, cases{k, 1});
end
end

function invalid()
% Outside the grammar of 8.1
bad = {'INV', 'Inv', 'neg', 'aff', 'aff()', 'aff(1)', 'aff(1,2,3)', 'aff(1;2)', 'aff(1,2', ...
    'aff 1,2', 'aff(a,b)', 'aff(inf,0)', 'aff(nan,0)', 'aff(1,0x10)', 'aff(1e,2)', 'aff(.,2)', ...
    'aff(1,2)x', 'xinv', 'aff(1,,2)', 'aff(--1,2)', 'aff(1,2)inv', 'aff(1,5,0)', 'aff(1, 2 )(', ...
    'aff(1 ,2)aff(1,2)'};
for k = 1:numel(bad)
    expect_error(@() recon.transform.parse(bad{k}), 'recon:transform:invalid');
end
% '1,5' is two numbers, not a decimal comma
expect_error(@() recon.transform.parse('aff(1,5,1)'), 'recon:transform:invalid');
expect_error(@() recon.transform.parse(5), 'recon:transform:invalid');
end

function apply_floats()
% x*s + o, not (x + o)*s (8.2.1)
t = recon.transform.parse('aff(2,3)');
expect_same(recon.transform.apply(t, [1 2 -1]), [5 7 1]);
expect_same(recon.transform.apply(recon.transform.parse('inv'), [1 -2 0]), -[1 -2 0]);
% float 32 data: aff in double precision, giving doubles (8.2.2); inv keeps single
x = single([0.1 0.2]);
expect_same(recon.transform.apply(t, x), double(x) * 2 + 3);
expect_same(recon.transform.apply(recon.transform.parse('inv'), x), -x);
end

function apply_booleans()
% Booleans are not numbers: aff leaves them, inv is a logical not (8.2.3)
expect_same(recon.transform.apply(recon.transform.parse('aff(2,3)'), [true false]), [true false]);
expect_same(recon.transform.apply(recon.transform.parse('inv'), [true false]), [false true]);
end

function apply_integers()
expect_same(recon.transform.apply(recon.transform.parse('inv'), int64([1 -2 0])), int64([-1 2 0]));
% aff gives doubles even from integers (8.2.2)
expect_same(recon.transform.apply(recon.transform.parse('aff(0.5,1)'), int64([2 3])), [2 2.5]);
expect_same(recon.transform.apply(recon.transform.parse('inv'), int32([4 5])), int64([-4 -5]));
end

function apply_integer_edges()
inv = recon.transform.parse('inv');
expect_same(recon.transform.apply(inv, intmax('int64')), -intmax('int64'));
% int64's minimum has no int64 negation
expect_same(recon.transform.apply(inv, [intmin('int64') int64(1)]), [2^63 -1]);
% uint64 values up to 2^63 negate exactly into int64
expect_same(recon.transform.apply(inv, [bitshift(uint64(1), 63) uint64(5)]), [intmin('int64') int64(-5)]);
expect_same(recon.transform.apply(inv, intmax('uint64')), -double(intmax('uint64')));
end

function apply_cells()
t = recon.transform.parse('aff(10,1)');
values = {1.5, int64(2), true, 'text', [], {1}, uint8([1 2])};
expect_same(recon.transform.apply(t, values), {16, 21, true, 'text', [], {1}, uint8([1 2])});
expect_same(recon.transform.apply(recon.transform.parse('inv'), values), ...
    {-1.5, int64(-2), false, 'text', [], {1}, uint8([1 2])});
end

function format_round_trips()
expect_same(recon.transform.to_text(struct('kind', 'inv')), 'inv');
cases = [0.1, 2; -3, 1e21; 5e-7, -0.25; pi, -exp(1); 1/3, 0; 123456789012, -1e-300];
for k = 1:size(cases, 1)
    t = struct('kind', 'aff', 'scale', cases(k, 1), 'offset', cases(k, 2));
    text = recon.transform.to_text(t);
    expect_same(recon.transform.parse(text), t, text);
end
expect_same(recon.transform.to_text(struct('kind', 'aff', 'scale', 0.1, 'offset', 2)), 'aff(0.1,2)');
expect_error(@() recon.transform.to_text(struct('kind', 'aff', 'scale', Inf, 'offset', 0)), ...
    'recon:transform:invalid');
expect_error(@() recon.transform.to_text(struct('kind', 'aff', 'scale', 1, 'offset', NaN)), ...
    'recon:transform:invalid');
expect_error(@() recon.transform.to_text([]), 'recon:transform:invalid');
end
