# Walk-in pilot queue

- [x] Stage 1: baseline build and source scale audit. Single-cell pilots fail the floor-area requirement.
- [ ] Stage 2: exterior and entrance polish.
- [ ] Stage 3: in-place builder BLOCKED by physical scale for every pilot.
- [ ] Stage 4: retain existing instanced entry; exterior fallback only.
- [ ] Stage 5: physical entry and evacuation BLOCKED for this footprint. Studio Not run.
- [ ] Stage 6: local regression checks and Studio matrix.

Baseline output: Built project to CitySimulator.rbxlx
### Rojo (exit 0)
~~~text
Building project 'CitySimulator'
Built project to CitySimulator.rbxlx
~~~
### StyLua (exit 0)
~~~text
~~~
### Selene (exit 0)
~~~text
Results:
0 errors
0 warnings
0 parse errors
~~~
### Analyzer (exit 1)
~~~text
./src/server/Services/BuildingVisualFactory.luau(9,16): TypeError: Unknown require: unsupported path
./src/server/Services/BuildingVisualFactory.luau(10,22): TypeError: Unknown require: unsupported path
./src/server/Services/BuildingVisualFactory.luau(11,28): TypeError: Unknown require: unsupported path
./src/server/Services/BuildingVisualFactory.luau(12,18): TypeError: Unknown require: unsupported path
./src/server/Services/BuildingVisualFactory.luau(13,15): TypeError: Unknown require: unsupported path
./src/server/Services/BuildingVisualFactory.luau(14,28): TypeError: Unknown require: unsupported path
./src/server/Services/BuildingVisualFactory.luau(15,23): TypeError: Unknown require: unsupported path
./src/server/Services/BuildingVisualFactory.luau(16,21): TypeError: Unknown require: unsupported path
./src/server/Services/BuildingVisualFactory.luau(19,22): TypeError: Unknown require: unsupported path
./src/server/Services/BuildingVisualFactory.luau(133,22): TypeError: Unknown require: unsupported path
./src/server/Services/BuildingVisualFactory.luau(163,10): TypeError: Unknown require: unsupported path
./src/server/Services/BuildingVisualFactory.luau(367,23): TypeError: Unknown require: unsupported path
./src/server/Services/BuildingVisualFactory.luau(409,10): TypeError: Unknown require: unsupported path
./src/server/Services/BuildingVisualFactory.luau(370,10): TypeError: Unknown require: unsupported path
./src/server/Services/BuildingVisualFactory.luau(7,27): TypeError: Unknown global 'game'; consider assigning to it first
./src/server/Services/BuildingVisualFactory.luau(19,30): TypeError: Unknown global 'script'; consider assigning to it first
./src/server/Services/BuildingVisualFactory.luau(22,2): TypeError: Unknown global 'Color3'; consider assigning to it first
./src/server/Services/BuildingVisualFactory.luau(23,2): TypeError: Unknown global 'Color3'; consider assigning to it first
./src/server/Services/BuildingVisualFactory.luau(24,2): TypeError: Unknown global 'Color3'; consider assigning to it first
./src/server/Services/BuildingVisualFactory.luau(25,2): TypeError: Unknown global 'Color3'; consider assigning to it first
./src/server/Services/BuildingVisualFactory.luau(26,2): TypeError: Unknown global 'Color3'; consider assigning to it first
./src/server/Services/BuildingVisualFactory.luau(27,2): TypeError: Unknown global 'Color3'; consider assigning to it first
./src/server/Services/BuildingVisualFactory.luau(30,2): TypeError: Unknown global 'Color3'; consider assigning to it first
./src/server/Services/BuildingVisualFactory.luau(31,2): TypeError: Unknown global 'Color3'; consider assigning to it first
./src/server/Services/BuildingVisualFactory.luau(32,2): TypeError: Unknown global 'Color3'; consider assigning to it first
./src/server/Services/BuildingVisualFactory.luau(33,2): TypeError: Unknown global 'Color3'; consider assigning to it first
./src/server/Services/BuildingVisualFactory.luau(34,2): TypeError: Unknown global 'Color3'; consider assigning to it first
./src/server/Services/BuildingVisualFactory.luau(35,2): TypeError: Unknown global 'Color3'; consider assigning to it first
./src/server/Services/BuildingVisualFactory.luau(38,31): TypeError: Unknown type 'Color3'
./src/server/Services/BuildingVisualFactory.luau(39,9): TypeError: Unknown global 'Color3'; consider assigning to it first
./src/server/Services/BuildingVisualFactory.luau(40,14): TypeError: Operator '*' could not be applied to operands of types unknown and number; there is no corresponding overload for __mul
./src/server/Services/BuildingVisualFactory.luau(41,14): TypeError: Operator '*' could not be applied to operands of types unknown and number; there is no corresponding overload for __mul
./src/server/Services/BuildingVisualFactory.luau(42,14): TypeError: Operator '*' could not be applied to operands of types unknown and number; there is no corresponding overload for __mul
./src/server/Services/BuildingVisualFactory.luau(38,56): TypeError: Unknown type 'Color3'
./src/server/Services/BuildingVisualFactory.luau(47,10): TypeError: Unknown type 'Instance'
./src/server/Services/BuildingVisualFactory.luau(49,8): TypeError: Unknown type 'Vector3'
./src/server/Services/BuildingVisualFactory.luau(50,6): TypeError: Unknown type 'CFrame'
./src/server/Services/BuildingVisualFactory.luau(51,9): TypeError: Unknown type 'Color3'
./src/server/Services/BuildingVisualFactory.luau(52,12): TypeError: Unknown type 'Enum.Material'
./src/server/Services/BuildingVisualFactory.luau(55,12): TypeError: Unknown global 'Instance'; consider assigning to it first
./src/server/Services/BuildingVisualFactory.luau(66,17): TypeError: Unknown global 'Enum'; consider assigning to it first
./src/server/Services/BuildingVisualFactory.luau(67,20): TypeError: Unknown global 'Enum'; consider assigning to it first
./src/server/Services/BuildingVisualFactory.luau(54,4): TypeError: Unknown type 'Part'
./src/server/Services/BuildingVisualFactory.luau(72,36): TypeError: Unknown type 'Types.BuildingStatus'
./src/server/Services/BuildingVisualFactory.luau(91,61): TypeError: Unknown type 'Model'
./src/server/Services/BuildingVisualFactory.luau(91,76): TypeError: Unknown type 'Types.BuildingStatus'
./src/server/Services/BuildingVisualFactory.luau(106,13): TypeError: Unknown global 'Instance'; consider assigning to it first
./src/server/Services/BuildingVisualFactory.luau(111,19): TypeError: Unknown global 'Vector3'; consider assigning to it first
./src/server/Services/BuildingVisualFactory.luau(111,34): TypeError: Operator '*' could not be applied to operands of types unknown and number; there is no corresponding overload for __mul
./src/server/Services/BuildingVisualFactory.luau(111,34): TypeError: Operator '*' could not be applied to operands of types unknown and number; there is no corresponding overload for __mul
./src/server/Services/BuildingVisualFactory.luau(116,16): TypeError: Unknown global 'Instance'; consider assigning to it first
./src/server/Services/BuildingVisualFactory.luau(118,15): TypeError: Unknown global 'UDim2'; consider assigning to it first
./src/server/Services/BuildingVisualFactory.luau(119,59): TypeError: Unknown global 'Color3'; consider assigning to it first
./src/server/Services/BuildingVisualFactory.luau(121,21): TypeError: Unknown global 'Color3'; consider assigning to it first
./src/server/Services/BuildingVisualFactory.luau(122,15): TypeError: Unknown global 'Enum'; consider assigning to it first
./src/server/Services/BuildingVisualFactory.luau(126,17): TypeError: Unknown global 'Instance'; consider assigning to it first
./src/server/Services/BuildingVisualFactory.luau(127,24): TypeError: Unknown global 'UDim'; consider assigning to it first
./src/server/Services/BuildingVisualFactory.luau(133,30): TypeError: Unknown global 'script'; consider assigning to it first
./src/server/Services/BuildingVisualFactory.luau(142,11): TypeError: Unknown global 'Vector3'; consider assigning to it first
./src/server/Services/BuildingVisualFactory.luau(145,9): TypeError: Unknown global 'Vector3'; consider assigning to it first
./src/server/Services/BuildingVisualFactory.luau(132,50): TypeError: Unknown type 'Vector3'
./src/server/Services/BuildingVisualFactory.luau(148,39): TypeError: Unknown type 'Types.BuildingData'
./src/server/Services/BuildingVisualFactory.luau(149,34): TypeError: Operator '*' could not be applied to operands of types unknown and number; there is no corresponding overload for __mul
./src/server/Services/BuildingVisualFactory.luau(149,54): TypeError: Operator '*' could not be applied to operands of types unknown and number; there is no corresponding overload for __mul
./src/server/Services/BuildingVisualFactory.luau(149,34): TypeError: Operator '*' could not be applied to operands of types unknown and number; there is no corresponding overload for __mul
./src/server/Services/BuildingVisualFactory.luau(149,34): TypeError: Operator '*' could not be applied to operands of types unknown and number; there is no corresponding overload for __mul
./src/server/Services/BuildingVisualFactory.luau(149,15): TypeError: Operator '*' could not be applied to operands of types unknown and number; there is no corresponding overload for __mul
./src/server/Services/BuildingVisualFactory.luau(149,15): TypeError: Operator '*' could not be applied to operands of types unknown and number; there is no corresponding overload for __mul
./src/server/Services/BuildingVisualFactory.luau(149,15): TypeError: Type function instance or<T, add<mul<unknown, number>, mul<unknown, number>>> depends on generic function parameters but does not appear in the function signature; this construct cannot be type-checked at this time
./src/server/Services/BuildingVisualFactory.luau(150,19): TypeError: Expected this to be 'T', but got 'or<T, add<mul<unknown, number>, mul<unknown, number>>>'
./src/server/Services/BuildingVisualFactory.luau(154,8): TypeError: Unknown global 'Vector3'; consider assigning to it first
./src/server/Services/BuildingVisualFactory.luau(155,73): TypeError: Unknown global 'Vector3'; consider assigning to it first
./src/server/Services/BuildingVisualFactory.luau(156,73): TypeError: Unknown global 'Vector3'; consider assigning to it first
./src/server/Services/BuildingVisualFactory.luau(157,8): TypeError: Unknown global 'Vector3'; consider assigning to it first
./src/server/Services/BuildingVisualFactory.luau(158,20): TypeError: Unknown global 'Vector3'; consider assigning to it first
./src/server/Services/BuildingVisualFactory.luau(160,26): TypeError: Unknown global 'Vector3'; consider assigning to it first
./src/server/Services/BuildingVisualFactory.luau(163,18): TypeError: Unknown global 'script'; consider assigning to it first
./src/server/Services/BuildingVisualFactory.luau(168,16): TypeError: Unknown global 'Instance'; consider assigning to it first
./src/server/Services/BuildingVisualFactory.luau(169,15): TypeError: Operator '..' could not be applied to operands of types string and unknown; there is no corresponding overload for __concat
./src/server/Services/BuildingVisualFactory.luau(185,23): TypeError: Unknown global 'Vector3'; consider assigning to it first
./src/server/Services/BuildingVisualFactory.luau(189,3): TypeError: Unknown global 'Vector3'; consider assigning to it first
./src/server/Services/BuildingVisualFactory.luau(190,3): TypeError: Unknown global 'CFrame'; consider assigning to it first
./src/server/Services/BuildingVisualFactory.luau(191,3): TypeError: Unknown global 'Color3'; consider assigning to it first
./src/server/Services/BuildingVisualFactory.luau(192,3): TypeError: Unknown global 'Enum'; consider assigning to it first
./src/server/Services/BuildingVisualFactory.luau(198,3): TypeError: Unknown global 'Vector3'; consider assigning to it first
./src/server/Services/BuildingVisualFactory.luau(199,3): TypeError: Unknown global 'CFrame'; consider assigning to it first
./src/server/Services/BuildingVisualFactory.luau(200,18): TypeError: Unknown global 'Color3'; consider assigning to it first
./src/server/Services/BuildingVisualFactory.luau(201,3): TypeError: Unknown global 'Enum'; consider assigning to it first
./src/server/Services/BuildingVisualFactory.luau(209,3): TypeError: Unknown global 'Vector3'; consider assigning to it first
./src/server/Services/BuildingVisualFactory.luau(210,3): TypeError: Unknown global 'CFrame'; consider assigning to it first
./src/server/Services/BuildingVisualFactory.luau(212,3): TypeError: Unknown global 'Enum'; consider assigning to it first
./src/server/Services/BuildingVisualFactory.luau(222,3): TypeError: Unknown global 'Vector3'; consider assigning to it first
./src/server/Services/BuildingVisualFactory.luau(223,3): TypeError: Unknown global 'CFrame'; consider assigning to it first
./src/server/Services/BuildingVisualFactory.luau(224,3): TypeError: Unknown global 'Color3'; consider assigning to it first
./src/server/Services/BuildingVisualFactory.luau(225,3): TypeError: Unknown global 'Enum'; consider assigning to it first
./src/server/Services/BuildingVisualFactory.luau(232,4): TypeError: Unknown global 'Vector3'; consider assigning to it first
./src/server/Services/BuildingVisualFactory.luau(233,4): TypeError: Unknown global 'CFrame'; consider assigning to it first
./src/server/Services/BuildingVisualFactory.luau(234,4): TypeError: Unknown global 'Color3'; consider assigning to it first
./src/server/Services/BuildingVisualFactory.luau(235,4): TypeError: Unknown global 'Enum'; consider assigning to it first
./src/server/Services/BuildingVisualFactory.luau(255,13): TypeError: Unknown global 'Vector3'; consider assigning to it first
./src/server/Services/BuildingVisualFactory.luau(256,13): TypeError: Unknown global 'Vector3'; consider assigning to it first
./src/server/Services/BuildingVisualFactory.luau(257,7): TypeError: Unknown global 'CFrame'; consider assigning to it first
./src/server/Services/BuildingVisualFactory.luau(261,11): TypeError: Unknown global 'Vector3'; consider assigning to it first
./src/server/Services/BuildingVisualFactory.luau(263,7): TypeError: Unknown global 'Color3'; consider assigning to it first
./src/server/Services/BuildingVisualFactory.luau(264,7): TypeError: Unknown global 'Enum'; consider assigning to it first
./src/server/Services/BuildingVisualFactory.luau(273,68): TypeError: Unknown global 'Vector3'; consider assigning to it first
./src/server/Services/BuildingVisualFactory.luau(277,3): TypeError: Unknown global 'Vector3'; consider assigning to it first
./src/server/Services/BuildingVisualFactory.luau(278,3): TypeError: Unknown global 'CFrame'; consider assigning to it first
./src/server/Services/BuildingVisualFactory.luau(279,3): TypeError: Unknown global 'Color3'; consider assigning to it first
./src/server/Services/BuildingVisualFactory.luau(280,3): TypeError: Unknown global 'Enum'; consider assigning to it first
./src/server/Services/BuildingVisualFactory.luau(286,3): TypeError: Unknown global 'Vector3'; consider assigning to it first
./src/server/Services/BuildingVisualFactory.luau(287,3): TypeError: Unknown global 'CFrame'; consider assigning to it first
./src/server/Services/BuildingVisualFactory.luau(288,3): TypeError: Unknown global 'Color3'; consider assigning to it first
./src/server/Services/BuildingVisualFactory.luau(289,3): TypeError: Unknown global 'Enum'; consider assigning to it first
./src/server/Services/BuildingVisualFactory.luau(293,22): TypeError: Unknown global 'Instance'; consider assigning to it first
./src/server/Services/BuildingVisualFactory.luau(295,25): TypeError: Unknown global 'Vector3'; consider assigning to it first
./src/server/Services/BuildingVisualFactory.luau(297,18): TypeError: Unknown global 'Instance'; consider assigning to it first
./src/server/Services/BuildingVisualFactory.luau(301,28): TypeError: Unknown global 'Enum'; consider assigning to it first
./src/server/Services/BuildingVisualFactory.luau(302,27): TypeError: Unknown global 'Enum'; consider assigning to it first
./src/server/Services/BuildingVisualFactory.luau(312,3): TypeError: Unknown global 'Vector3'; consider assigning to it first
./src/server/Services/BuildingVisualFactory.luau(313,3): TypeError: Unknown global 'CFrame'; consider assigning to it first
./src/server/Services/BuildingVisualFactory.luau(314,49): TypeError: Unknown global 'Vector3'; consider assigning to it first
./src/server/Services/BuildingVisualFactory.luau(317,3): TypeError: Unknown global 'Color3'; consider assigning to it first
./src/server/Services/BuildingVisualFactory.luau(318,3): TypeError: Unknown global 'Enum'; consider assigning to it first
./src/server/Services/BuildingVisualFactory.luau(325,4): TypeError: Unknown global 'Vector3'; consider assigning to it first
./src/server/Services/BuildingVisualFactory.luau(326,4): TypeError: Unknown global 'CFrame'; consider assigning to it first
./src/server/Services/BuildingVisualFactory.luau(329,8): TypeError: Unknown global 'Vector3'; consider assigning to it first
./src/server/Services/BuildingVisualFactory.luau(331,4): TypeError: Unknown global 'Color3'; consider assigning to it first
./src/server/Services/BuildingVisualFactory.luau(332,4): TypeError: Unknown global 'Enum'; consider assigning to it first
./src/server/Services/BuildingVisualFactory.luau(148,60): TypeError: Unknown type 'Model'
./src/server/Services/BuildingVisualFactory.luau(352,44): TypeError: Unknown type 'Types.BuildingData'
./src/server/Services/BuildingVisualFactory.luau(359,34): TypeError: Operator '*' could not be applied to operands of types unknown and number; there is no corresponding overload for __mul
./src/server/Services/BuildingVisualFactory.luau(359,54): TypeError: Operator '*' could not be applied to operands of types unknown and number; there is no corresponding overload for __mul
./src/server/Services/BuildingVisualFactory.luau(359,34): TypeError: Operator '*' could not be applied to operands of types unknown and number; there is no corresponding overload for __mul
./src/server/Services/BuildingVisualFactory.luau(359,34): TypeError: Operator '*' could not be applied to operands of types unknown and number; there is no corresponding overload for __mul
./src/server/Services/BuildingVisualFactory.luau(359,34): TypeError: Operator '*' could not be applied to operands of types unknown and number; there is no corresponding overload for __mul
./src/server/Services/BuildingVisualFactory.luau(359,34): TypeError: Operator '*' could not be applied to operands of types unknown and number; there is no corresponding overload for __mul
./src/server/Services/BuildingVisualFactory.luau(359,15): TypeError: Operator '*' could not be applied to operands of types unknown and number; there is no corresponding overload for __mul
./src/server/Services/BuildingVisualFactory.luau(359,15): TypeError: Operator '*' could not be applied to operands of types unknown and number; there is no corresponding overload for __mul
./src/server/Services/BuildingVisualFactory.luau(359,15): TypeError: Type function instance or<T, add<add<mul<unknown, number>, mul<unknown, number>>, number>> depends on generic function parameters but does not appear in the function signature; this construct cannot be type-checked at this time
./src/server/Services/BuildingVisualFactory.luau(360,19): TypeError: Expected this to be 'T', but got 'or<T, add<add<mul<unknown, number>, mul<unknown, number>>, number>>'
./src/server/Services/BuildingVisualFactory.luau(370,18): TypeError: Unknown global 'script'; consider assigning to it first
./src/server/Services/BuildingVisualFactory.luau(380,10): TypeError: Unknown global 'Color3'; consider assigning to it first
./src/server/Services/BuildingVisualFactory.luau(387,20): TypeError: Unknown global 'Vector3'; consider assigning to it first
./src/server/Services/BuildingVisualFactory.luau(389,16): TypeError: Unknown global 'Instance'; consider assigning to it first
./src/server/Services/BuildingVisualFactory.luau(409,18): TypeError: Unknown global 'script'; consider assigning to it first
./src/server/Services/BuildingVisualFactory.luau(421,3): TypeError: Unknown global 'Vector3'; consider assigning to it first
./src/server/Services/BuildingVisualFactory.luau(422,3): TypeError: Unknown global 'CFrame'; consider assigning to it first
./src/server/Services/BuildingVisualFactory.luau(423,46): TypeError: Unknown global 'Color3'; consider assigning to it first
./src/server/Services/BuildingVisualFactory.luau(424,3): TypeError: Unknown global 'Enum'; consider assigning to it first
./src/server/Services/BuildingVisualFactory.luau(433,4): TypeError: Unknown global 'Vector3'; consider assigning to it first
./src/server/Services/BuildingVisualFactory.luau(434,4): TypeError: Unknown global 'CFrame'; consider assigning to it first
./src/server/Services/BuildingVisualFactory.luau(435,4): TypeError: Unknown global 'Color3'; consider assigning to it first
./src/server/Services/BuildingVisualFactory.luau(436,4): TypeError: Unknown global 'Enum'; consider assigning to it first
./src/server/Services/BuildingVisualFactory.luau(443,8): TypeError: Unknown global 'Enum'; consider assigning to it first
./src/server/Services/BuildingVisualFactory.luau(444,68): TypeError: Unknown global 'Enum'; consider assigning to it first
./src/server/Services/BuildingVisualFactory.luau(445,71): TypeError: Unknown global 'Enum'; consider assigning to it first
./src/server/Services/BuildingVisualFactory.luau(447,8): TypeError: Unknown global 'Enum'; consider assigning to it first
./src/server/Services/BuildingVisualFactory.luau(452,3): TypeError: Unknown global 'Vector3'; consider assigning to it first
./src/server/Services/BuildingVisualFactory.luau(453,3): TypeError: Unknown global 'CFrame'; consider assigning to it first
./src/server/Services/BuildingVisualFactory.luau(464,4): TypeError: Unknown global 'Vector3'; consider assigning to it first
./src/server/Services/BuildingVisualFactory.luau(465,4): TypeError: Unknown global 'CFrame'; consider assigning to it first
./src/server/Services/BuildingVisualFactory.luau(466,15): TypeError: Unknown global 'Color3'; consider assigning to it first
./src/server/Services/BuildingVisualFactory.luau(480,33): TypeError: Unknown global 'Color3'; consider assigning to it first
./src/server/Services/BuildingVisualFactory.luau(486,5): TypeError: Unknown global 'Vector3'; consider assigning to it first
./src/server/Services/BuildingVisualFactory.luau(487,5): TypeError: Unknown global 'CFrame'; consider assigning to it first
./src/server/Services/BuildingVisualFactory.luau(489,5): TypeError: Unknown global 'Enum'; consider assigning to it first
./src/server/Services/BuildingVisualFactory.luau(497,59): TypeError: Unknown global 'Color3'; consider assigning to it first
./src/server/Services/BuildingVisualFactory.luau(499,29): TypeError: Unknown global 'Color3'; consider assigning to it first
./src/server/Services/BuildingVisualFactory.luau(534,12): TypeError: Unknown global 'Vector3'; consider assigning to it first
./src/server/Services/BuildingVisualFactory.luau(535,12): TypeError: Unknown global 'Vector3'; consider assigning to it first
./src/server/Services/BuildingVisualFactory.luau(540,7): TypeError: Unknown global 'CFrame'; consider assigning to it first
./src/server/Services/BuildingVisualFactory.luau(540,49): TypeError: Unknown global 'Vector3'; consider assigning to it first
./src/server/Services/BuildingVisualFactory.luau(542,7): TypeError: Unknown global 'Enum'; consider assigning to it first
./src/server/Services/BuildingVisualFactory.luau(553,20): TypeError: Unknown global 'Color3'; consider assigning to it first
./src/server/Services/BuildingVisualFactory.luau(554,62): TypeError: Unknown global 'Vector3'; consider assigning to it first
./src/server/Services/BuildingVisualFactory.luau(556,8): TypeError: Unknown global 'Vector3'; consider assigning to it first
./src/server/Services/BuildingVisualFactory.luau(557,8): TypeError: Unknown global 'Vector3'; consider assigning to it first
./src/server/Services/BuildingVisualFactory.luau(559,8): TypeError: Unknown global 'Vector3'; consider assigning to it first
./src/server/Services/BuildingVisualFactory.luau(560,8): TypeError: Unknown global 'Vector3'; consider assigning to it first
./src/server/Services/BuildingVisualFactory.luau(565,3): TypeError: Unknown global 'CFrame'; consider assigning to it first
./src/server/Services/BuildingVisualFactory.luau(566,42): TypeError: Unknown global 'Color3'; consider assigning to it first
./src/server/Services/BuildingVisualFactory.luau(566,77): TypeError: Unknown global 'Color3'; consider assigning to it first
./src/server/Services/BuildingVisualFactory.luau(567,3): TypeError: Unknown global 'Enum'; consider assigning to it first
./src/server/Services/BuildingVisualFactory.luau(574,3): TypeError: Unknown global 'CFrame'; consider assigning to it first
./src/server/Services/BuildingVisualFactory.luau(576,3): TypeError: Unknown global 'Enum'; consider assigning to it first
./src/server/Services/BuildingVisualFactory.luau(581,25): TypeError: Unknown global 'Enum'; consider assigning to it first
./src/server/Services/BuildingVisualFactory.luau(582,22): TypeError: Unknown global 'Color3'; consider assigning to it first
./src/server/Services/BuildingVisualFactory.luau(583,24): TypeError: Unknown global 'Enum'; consider assigning to it first
./src/server/Services/BuildingVisualFactory.luau(585,49): TypeError: Unknown global 'Enum'; consider assigning to it first
./src/server/Services/BuildingVisualFactory.luau(585,74): TypeError: Unknown global 'Enum'; consider assigning to it first
./src/server/Services/BuildingVisualFactory.luau(586,46): TypeError: Unknown global 'Color3'; consider assigning to it first
./src/server/Services/BuildingVisualFactory.luau(587,24): TypeError: Unknown global 'Enum'; consider assigning to it first
./src/server/Services/BuildingVisualFactory.luau(588,21): TypeError: Unknown global 'Color3'; consider assigning to it first
./src/server/Services/BuildingVisualFactory.luau(596,19): TypeError: Unknown global 'Instance'; consider assigning to it first
./src/server/Services/BuildingVisualFactory.luau(598,20): TypeError: Unknown global 'CFrame'; consider assigning to it first
./src/server/Services/BuildingVisualFactory.luau(600,18): TypeError: Unknown global 'Instance'; consider assigning to it first
./src/server/Services/BuildingVisualFactory.luau(607,28): TypeError: Unknown global 'Enum'; consider assigning to it first
./src/server/Services/BuildingVisualFactory.luau(608,27): TypeError: Unknown global 'Enum'; consider assigning to it first
./src/server/Services/BuildingVisualFactory.luau(617,4): TypeError: Unknown global 'Vector3'; consider assigning to it first
./src/server/Services/BuildingVisualFactory.luau(618,4): TypeError: Unknown global 'CFrame'; consider assigning to it first
./src/server/Services/BuildingVisualFactory.luau(618,31): TypeError: Unknown global 'Vector3'; consider assigning to it first
./src/server/Services/BuildingVisualFactory.luau(619,4): TypeError: Unknown global 'Color3'; consider assigning to it first
./src/server/Services/BuildingVisualFactory.luau(620,4): TypeError: Unknown global 'Enum'; consider assigning to it first
./src/server/Services/BuildingVisualFactory.luau(628,3): TypeError: Unknown global 'Vector3'; consider assigning to it first
./src/server/Services/BuildingVisualFactory.luau(633,3): TypeError: Unknown global 'CFrame'; consider assigning to it first
./src/server/Services/BuildingVisualFactory.luau(633,58): TypeError: Unknown global 'Vector3'; consider assigning to it first
./src/server/Services/BuildingVisualFactory.luau(634,3): TypeError: Unknown global 'Color3'; consider assigning to it first
./src/server/Services/BuildingVisualFactory.luau(635,3): TypeError: Unknown global 'Enum'; consider assigning to it first
./src/server/Services/BuildingVisualFactory.luau(644,6): TypeError: Unknown global 'Vector3'; consider assigning to it first
./src/server/Services/BuildingVisualFactory.luau(649,4): TypeError: Unknown global 'Vector3'; consider assigning to it first
./src/server/Services/BuildingVisualFactory.luau(654,4): TypeError: Unknown global 'CFrame'; consider assigning to it first
./src/server/Services/BuildingVisualFactory.luau(655,15): TypeError: Unknown global 'Color3'; consider assigning to it first
./src/server/Services/BuildingVisualFactory.luau(656,4): TypeError: Unknown global 'Enum'; consider assigning to it first
./src/server/Services/BuildingVisualFactory.luau(662,4): TypeError: Unknown global 'Vector3'; consider assigning to it first
./src/server/Services/BuildingVisualFactory.luau(667,4): TypeError: Unknown global 'CFrame'; consider assigning to it first
./src/server/Services/BuildingVisualFactory.luau(667,41): TypeError: Unknown global 'Vector3'; consider assigning to it first
./src/server/Services/BuildingVisualFactory.luau(668,4): TypeError: Unknown global 'Color3'; consider assigning to it first
./src/server/Services/BuildingVisualFactory.luau(669,4): TypeError: Unknown global 'Enum'; consider assigning to it first
./src/server/Services/BuildingVisualFactory.luau(676,65): TypeError: Unknown global 'Vector3'; consider assigning to it first
./src/server/Services/BuildingVisualFactory.luau(680,4): TypeError: Unknown global 'Vector3'; consider assigning to it first
./src/server/Services/BuildingVisualFactory.luau(681,4): TypeError: Unknown global 'CFrame'; consider assigning to it first
./src/server/Services/BuildingVisualFactory.luau(682,47): TypeError: Unknown global 'Color3'; consider assigning to it first
./src/server/Services/BuildingVisualFactory.luau(683,4): TypeError: Unknown global 'Enum'; consider assigning to it first
./src/server/Services/BuildingVisualFactory.luau(688,62): TypeError: Unknown global 'Vector3'; consider assigning to it first
./src/server/Services/BuildingVisualFactory.luau(693,10): TypeError: Unknown global 'Vector3'; consider assigning to it first
./src/server/Services/BuildingVisualFactory.luau(694,10): TypeError: Unknown global 'Vector3'; consider assigning to it first
./src/server/Services/BuildingVisualFactory.luau(695,4): TypeError: Unknown global 'CFrame'; consider assigning to it first
./src/server/Services/BuildingVisualFactory.luau(696,4): TypeError: Unknown global 'Color3'; consider assigning to it first
./src/server/Services/BuildingVisualFactory.luau(697,4): TypeError: Unknown global 'Enum'; consider assigning to it first
./src/server/Services/BuildingVisualFactory.luau(709,4): TypeError: Unknown global 'Vector3'; consider assigning to it first
./src/server/Services/BuildingVisualFactory.luau(710,4): TypeError: Unknown global 'CFrame'; consider assigning to it first
./src/server/Services/BuildingVisualFactory.luau(711,4): TypeError: Unknown global 'Color3'; consider assigning to it first
./src/server/Services/BuildingVisualFactory.luau(712,4): TypeError: Unknown global 'Enum'; consider assigning to it first
./src/server/Services/BuildingVisualFactory.luau(721,4): TypeError: Unknown global 'Vector3'; consider assigning to it first
./src/server/Services/BuildingVisualFactory.luau(722,4): TypeError: Unknown global 'CFrame'; consider assigning to it first
./src/server/Services/BuildingVisualFactory.luau(723,4): TypeError: Unknown global 'Color3'; consider assigning to it first
./src/server/Services/BuildingVisualFactory.luau(724,4): TypeError: Unknown global 'Enum'; consider assigning to it first
./src/server/Services/BuildingVisualFactory.luau(743,18): TypeError: Unknown global 'Instance'; consider assigning to it first
./src/server/Services/BuildingVisualFactory.luau(748,21): TypeError: Unknown global 'Enum'; consider assigning to it first
./src/server/Services/BuildingVisualFactory.luau(750,23): TypeError: Unknown global 'Enum'; consider assigning to it first
./src/server/Services/BuildingVisualFactory.luau(751,26): TypeError: Unknown global 'Enum'; consider assigning to it first
./src/server/Services/BuildingVisualFactory.luau(754,18): TypeError: Unknown global 'Vector3'; consider assigning to it first
./src/server/Services/BuildingVisualFactory.luau(755,20): TypeError: Unknown global 'CFrame'; consider assigning to it first
./src/server/Services/BuildingVisualFactory.luau(756,8): TypeError: Unknown global 'CFrame'; consider assigning to it first
./src/server/Services/BuildingVisualFactory.luau(758,18): TypeError: Unknown global 'Vector3'; consider assigning to it first
./src/server/Services/BuildingVisualFactory.luau(759,20): TypeError: Unknown global 'CFrame'; consider assigning to it first
./src/server/Services/BuildingVisualFactory.luau(760,8): TypeError: Unknown global 'CFrame'; consider assigning to it first
./src/server/Services/BuildingVisualFactory.luau(769,4): TypeError: Unknown global 'Vector3'; consider assigning to it first
./src/server/Services/BuildingVisualFactory.luau(770,4): TypeError: Unknown global 'CFrame'; consider assigning to it first
./src/server/Services/BuildingVisualFactory.luau(772,4): TypeError: Unknown global 'Enum'; consider assigning to it first
./src/server/Services/BuildingVisualFactory.luau(778,4): TypeError: Unknown global 'Vector3'; consider assigning to it first
./src/server/Services/BuildingVisualFactory.luau(779,4): TypeError: Unknown global 'CFrame'; consider assigning to it first
./src/server/Services/BuildingVisualFactory.luau(781,4): TypeError: Unknown global 'Enum'; consider assigning to it first
./src/server/Services/BuildingVisualFactory.luau(789,4): TypeError: Unknown global 'Vector3'; consider assigning to it first
./src/server/Services/BuildingVisualFactory.luau(790,4): TypeError: Unknown global 'CFrame'; consider assigning to it first
./src/server/Services/BuildingVisualFactory.luau(792,4): TypeError: Unknown global 'Enum'; consider assigning to it first
./src/server/Services/BuildingVisualFactory.luau(798,5): TypeError: Unknown global 'Vector3'; consider assigning to it first
./src/server/Services/BuildingVisualFactory.luau(799,5): TypeError: Unknown global 'CFrame'; consider assigning to it first
./src/server/Services/BuildingVisualFactory.luau(800,16): TypeError: Unknown global 'Color3'; consider assigning to it first
./src/server/Services/BuildingVisualFactory.luau(801,5): TypeError: Unknown global 'Enum'; consider assigning to it first
./src/server/Services/BuildingVisualFactory.luau(810,4): TypeError: Unknown global 'Vector3'; consider assigning to it first
./src/server/Services/BuildingVisualFactory.luau(811,4): TypeError: Unknown global 'CFrame'; consider assigning to it first
./src/server/Services/BuildingVisualFactory.luau(813,4): TypeError: Unknown global 'Enum'; consider assigning to it first
./src/server/Services/BuildingVisualFactory.luau(823,4): TypeError: Unknown global 'Vector3'; consider assigning to it first
./src/server/Services/BuildingVisualFactory.luau(824,4): TypeError: Unknown global 'CFrame'; consider assigning to it first
./src/server/Services/BuildingVisualFactory.luau(825,4): TypeError: Unknown global 'Color3'; consider assigning to it first
./src/server/Services/BuildingVisualFactory.luau(826,4): TypeError: Unknown global 'Enum'; consider assigning to it first
./src/server/Services/BuildingVisualFactory.luau(836,4): TypeError: Unknown global 'Vector3'; consider assigning to it first
./src/server/Services/BuildingVisualFactory.luau(837,4): TypeError: Unknown global 'CFrame'; consider assigning to it first
./src/server/Services/BuildingVisualFactory.luau(838,4): TypeError: Unknown global 'Color3'; consider assigning to it first
./src/server/Services/BuildingVisualFactory.luau(839,4): TypeError: Unknown global 'Enum'; consider assigning to it first
./src/server/Services/BuildingVisualFactory.luau(845,65): TypeError: Unknown global 'Vector3'; consider assigning to it first
./src/server/Services/BuildingVisualFactory.luau(849,3): TypeError: Unknown global 'Vector3'; consider assigning to it first
./src/server/Services/BuildingVisualFactory.luau(854,3): TypeError: Unknown global 'CFrame'; consider assigning to it first
./src/server/Services/BuildingVisualFactory.luau(855,3): TypeError: Unknown global 'Color3'; consider assigning to it first
./src/server/Services/BuildingVisualFactory.luau(856,3): TypeError: Unknown global 'Enum'; consider assigning to it first
./src/server/Services/BuildingVisualFactory.luau(862,27): TypeError: Unknown global 'Color3'; consider assigning to it first
./src/server/Services/BuildingVisualFactory.luau(352,86): TypeError: Unknown type 'Model'
./src/server/Services/BuildingVisualFactory.luau(891,52): TypeError: Unknown type 'Model'
./src/server/Services/BuildingVisualFactory.luau(891,65): TypeError: Unknown type 'Types.BuildingData'
./src/server/Services/BuildingVisualFactory.luau(909,27): TypeError: Unknown global 'Color3'; consider assigning to it first
./src/server/Services/BuildingVisualFactory.luau(905,49): UnknownType: Unknown type 'Color3'
~~~
### Lune (exit 0)
~~~text
Architecture: 330 catalog/level/tier cases passed for determinism, detail caps, and flag-off behavior
PASS missing fields mean no bond
PASS NaN/inf/negative sanitized
PASS total owed is principal + 10%
PASS eligible when broke with no income
PASS eligible at $149
PASS refused at $150
PASS refused with positive income
PASS refused on NaN money
PASS refused on NaN income
PASS issue sets debt and count
PASS second bond refused (lifetime cap)
PASS refused after repaid (cap still 1)
PASS refused while debt outstanding
PASS repay 15% of income
PASS repay capped by debt
PASS repay never makes money negative
PASS no repay when money <= 0
PASS no repay without income
PASS no repay when debt cleared
PASS no repay on NaN income
PASS repayment converges to exactly total owed
EmergencyBondRules: 21 checks passed
90 fixed facade mappings passed
PASS flag OFF reproduces baseline unchanged
PASS LOD budgets and monotonic scaling checks passed
PASS variant functional equivalence & seed determinism passed
PASS guide requires road, zone, home, supplied power, and supplied water
PASS first-home boost requires an eligible lot and never boosts an existing housing stock
PASS advice prioritizes verified needs and uses the existing refund path
PASS placement rejection messages explain the next action
PASS mobile default visualQuality preserves saved values and applies only to new mobile cities
PASS Normal permits the third room
PASS Normal rejects a fourth room
PASS Existing room admits an eighth occupant
PASS Normal rejects a ninth occupant
PASS Low rejects a second room
PASS Low permits the fourth occupant
PASS Low rejects a fifth occupant
PASS Known seed maps to a stable variant
PASS Different seeds vary the layout
PASS Valid building ID accepted
PASS Empty and oversized IDs rejected
PASS Numeric, NaN, infinite and table IDs rejected
PASS Front door reach includes the exact limit
PASS Distant and behind-door positions rejected
PASS Non-finite positions rejected
PASS Negative distance, -inf frontage, and NaN frontage rejected
PASS Tower upper floor counts toward active room cap (Normal 3, Low 1)
PASS Tower interiors flag defaults OFF
PASS Three requests fit in the burst
PASS Fourth request is rejected
PASS One token refills after half a second
PASS Reuses the vacated spawn without duplicating the third player's slot
PASS Full spawn rows have no free spot
PASS walking onto the exit mat returns to the street
PASS entry spawn and next room cannot trigger the mat
25 interior checks passed
PASS 2x2 Commercial placement with frontage succeeds
PASS footprint resolves to four unique cells
PASS rotation turns the frontage edge
PASS rotation rejects frontage on the wrong edge
PASS overlap on any reserved cell is rejected
PASS mixed zoning is rejected
PASS partial footprint at map edge is rejected
PASS tower cost uses the four existing zone-cell prices
PASS refund uses the existing demolition rate
PASS demolish refund never exceeds construction cost (no money exploit)
PASS all four cardinal rotations accepted and invalid/non-finite rotations rejected
PASS utility overlap on footprint is rejected
PASS bus stop overlap on footprint is rejected
PASS road overlap on footprint is rejected
14 large-building rule checks passed
PASS large buildings default flag is OFF
PASS v1 ordinary save loads unchanged as v4
PASS v2 ordinary save loads unchanged as v4
PASS v3 ordinary save loads unchanged as v4
PASS v4 ordinary save loads unchanged as v4
PASS lazy bump keeps ordinary cities at v4
PASS lazy bump writes v5 only when a large building is present
PASS lazy bump returns to v4 after tower removal
PASS old v4 loader rejects v5 save (fails closed)
PASS v5 JSON round trip validates cleanly
PASS flag OFF refuses loading tower city so tower data is preserved
PASS v5 round trip preserves anchor, templateId, rotation, and occupancy
PASS corrupt v5 bad templateId rejected
PASS corrupt v5 bad rotation rejected
PASS corrupt v5 non-Commercial tower rejected
PASS corrupt v5 incomplete footprint zone rejected
PASS corrupt v5 1x1 overlap on tower footprint rejected
PASS corrupt v5 road overlap rejected
PASS corrupt v5 bus stop overlap rejected
PASS corrupt v5 without large building rejected
PASS v4 save containing largeBuilding rejected
PASS corrupt v5 non-level-5 tower rejected
PASS nonintegral schema version rejected
PASS createEmpty stays v4 with unset visualQuality
PASS existing save with visualQuality=2 stays 2
PASS existing save with visualQuality=1 stays 1
PASS existing save with visualQuality=3 stays 3
PASS legacy v3 save missing visualQuality stays nil (runtime defaults to 2)
PASS save without bond keeps fields absent and stays v4
PASS bond fields round-trip and stay v4
PASS invalid bond fields are clamped, not rejected
31 SaveValidator v1-v5 checks passed
PASS delete stores verified backup then tombstones slot
PASS tombstone includes backup checksum, deletedAt, app and schema versions
PASS restore accepts the matching tombstone
PASS restore refuses a live slot
PASS repeated delete resumes without changing the tombstone
PASS restore refuses a mismatched tombstone
PASS restore refuses a corrupt backup
PASS replaceTombstoneTransform atomically replaces matching tombstone
PASS replaceTombstoneTransform cancels if slot was restored concurrently
PASS replaceTombstoneTransform cancels on mismatched tombstone
PASS backupKey fits within 50 chars for 16-digit UserId
PASS deleting slot 1 requests preserving completed migration tombstone
PASS interruption after backup leaves live city and retry completes
PASS interruption after tombstone finishes index on retry
PASS slot race creates a newer verified backup before retry
PASS newer backup is never overwritten by older data
PASS lease expiry mid-delete prevents tombstone
17 pure deletion checks passed
PASS legacy v1 copies and verifies
PASS legacy v1 updates index only after copy verification
PASS legacy v2 copies and verifies
PASS legacy v2 updates index only after copy verification
PASS legacy v3 copies and verifies
PASS legacy v3 updates index only after copy verification
PASS legacy v4 copies and verifies
PASS legacy v4 updates index only after copy verification
PASS corrupt legacy is preserved without slot write
PASS migration double-run recognizes the same copy
PASS migration never changes the legacy source
PASS valid occupied slot is never overwritten by legacy copy
PASS mid-migration failure resumes from stage without replacing verified slot
PASS crash after markerless verification resumes into marker step
PASS markerless slot checksum conflict stops without overwrite
PASS index failure retries without replacing verified slot
PASS crash after verified stage write safely retries
PASS crash after marker write resumes only from staging
PASS crash after completed index retains staging
PASS corrupt stage fails closed during copying retry
PASS bad initial staging read leaves slot and index untouched
PASS failed index read prevents legacy read and all copying
PASS migration marker survives autosave snapshot without aliasing
PASS retry after complete ignores stage and performs no write
PASS rejoin after complete ignores stage and performs no write
PASS legacy changing mid-migration: staging wins and legacy is never reread
PASS missing staging during copying retry fails closed without rereading legacy
27 pure migration checks passed
PASS slot city keys are distinct
PASS slot key stays separate from legacy key
PASS index has exactly three empty slots
PASS empty slot allows new city
PASS occupied slot disallows new city
PASS copying migration slot blocks new city
PASS empty slot may retain completed migration tombstone
PASS valid index belongs to owner
PASS index rejects another owner
PASS index retains the optional completion flag
PASS create preserves the retained staging reference
PASS autosave preserves the retained staging reference
PASS delete preserves the retained staging reference
PASS restore preserves the retained staging reference
PASS rejects retained value boolean
PASS rejects retained value string
PASS rejects retained value number
PASS active lease contention never steals lock
PASS expired lease can be replaced
PASS wrong token cannot release lease
PASS release writes an expired lease and permits immediate reacquisition
PASS lease owner can renew only their lease
PASS other session cannot renew lease
PASS failed load blocks all writes
PASS write cannot target an inactive slot
PASS write can target the successfully loaded slot
PASS soft-delete backup retention is at least 30 days
PASS migrationStageKey fits within 50 chars for 16-digit UserId
28 pure slot checks passed
~~~

Fallback exterior implemented in b544a1c. Baseline regression output: PASS pilot defaults off; baseline simulation and save source comparison. This checks source equivalence only. Runtime whole-save, simulation and Studio checks: Not run. No in-place builder, room allocation, cap queue or evacuation changes were activated. Standalone analyzer reported Roblox type resolution errors.
